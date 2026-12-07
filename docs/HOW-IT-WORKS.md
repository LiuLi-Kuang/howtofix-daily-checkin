# 技术说明：为什么这样调 CLI

这份文档记录实现时确认过的事实，方便上游改版后快速定位问题。

## 1. 官方已经提供了命令行入口

`howtocode` 的 `dist/main.js` 里有四个非交互式子命令：

| 子命令 | 作用 |
| --- | --- |
| `howtocode doctor` | 环境自检（Node、登录态、网关连通性等） |
| `howtocode models` | 列出 `models.json` 里的模型，并标注账号能不能调 |
| `howtocode sessions` | 列出历史会话 |
| `howtocode checkin` | **领取每日额度**；加 `--status` 只查询 |

`checkin` 的返回值（从 `dist` 里的 `runCheckin` 逻辑整理）：

| 情况 | 输出 | 退出码 |
| --- | --- | --- |
| 未登录 | `howtocode: check-in needs a signed-in account. Open howtocode and run '/connect' first.`（stderr） | 1 |
| 功能被关闭 | `howtocode: check-in is disabled.` | 1 |
| 今天已领（带金额） | `  already claimed today: +$5.00` | 0 |
| 今天已领（未知金额） | `  already claimed today` | 0 |
| `--status` 且今天没领 | `  not claimed yet today` | 0 |
| 领取成功 | `  claimed +$5.00 for today` | 0 |
| 领取失败 | `howtocode: check-in failed: <原因>` | 1 |

所以脚本只需要两件事：跑 `--status` 判断分支，再跑一次正式领取，然后匹配 `claimed +\$([0-9.]+)`。

## 2. 额度规则来自服务端，不是本地判断

实测遇到的两个非错误情况，脚本都单独处理：

- **账号需注册满 1 小时**：`daily check-in failed: account must be at least 1 hour old before claiming the daily credit`
- **一天一次**：按服务端日期算，换个时区改本机时间没用

## 3. 踩过的坑：npm 会生成两个同名入口

`npm install -g howtocode` 之后，`npm` 的 prefix 目录里会同时出现：

```
howtocode        (sh 风格)
howtocode.cmd    (cmd 垫片)
howtocode.ps1    (PowerShell 垫片)
```

`Get-Command howtocode` 会命中 `.ps1`。在受限执行策略（`Restricted`，Windows 默认对新脚本的常见配置）下调用 `.ps1` 会直接报：

```
无法加载文件 ...howtocode.ps1，因为在此系统上禁止运行脚本。
```

因此 `checkin.ps1` 的 `Resolve-HowToCode` **优先找 `.cmd` / `.exe` / `.bat`**，再退回 `howtocode`，最后才按 npm prefix 拼路径。这是脚本能稳定跑起来的关键一行。

## 4. 登录态存在哪里

| 路径 | 内容 |
| --- | --- |
| `~/.howtocode/agent/auth.json` | `{"howtocode":{"type":"api_key","key":"sk-..."}}`（OAuth 或 `/connect` 后写入） |
| `~/.howtocode/agent/models.json` | 账号可用的模型目录（`/connect` 后写入） |
| `~/.howtocode/agent/settings.json` | 空闲超时、欢迎页是否看过等 |
| `~/.howtocode/agent/sessions/` | 会话 JSONL |
| `~/.howtocode/agent/connect-url.txt` | 上一次 OAuth 授权链接 |

脚本只在 v1.1.0 起的账号目录里写 `accounts\<名字>\auth.json`（保存你粘贴的 token，不打印、不外传），
其余状态一律只读 CLI 的 stdout/stderr，不解析远端响应。

## 5. 多账号：靠一个环境变量隔离

CLI 里决定"从哪读登录态"的是这段（`dist` 中压缩后）：

```js
g = process.env.HOWTOCODE_CODING_AGENT_DIR?.trim()
    || process.env.HOWTOFIX_CODING_AGENT_DIR?.trim()
    || <HOME>/.howtocode/agent
```

`auth.json`、`sessions/`、`models.json`、`usage-cache.json` 全部相对这个目录（`g`）。
所以 **给每个账号一个目录 + 设置这个环境变量 = 每个账号有独立的登录态与会话**，不需要改 CLI 本身。

实测三组对照：

| 操作 | 结果 |
| --- | --- |
| 默认目录跑 `checkin --status` | `not claimed yet today` |
| 把 auth.json 复制到临时目录，环境变量指向它 | `not claimed yet today`（读到同一账号） |
| 同一个临时目录里换成假 token | `check-in unavailable: the gateway rejected that token`（证明读的是该目录） |

脚本对每个账号目录设一次变量、跑一次 `checkin`，跑完恢复原值。

## 6. 踩过的坑：PowerShell 会把 stderr 折行

用 `& howtocode.cmd checkin --status 2>&1 | Out-String` 时，PowerShell 会把 stderr 当成
ErrorRecord 渲染，按控制台宽度折行并追加 `所在位置 / CategoryInfo / FullyQualifiedErrorId`：

```
howtocode.cmd : HowToCode: check-in unavailable: the gateway rejected that toke
n for the check-in status 所在位置 I:\一键签到\checkin.ps1:267 字符: 18
```

`toke` + 换行 + `n` 会让 `rejected that token` 这条正则失配，于是坏 token 被误判成
"状态无法识别"。用 `-replace '\s+',' '` 也救不回来（换行变成了空格，词还是断的）。

解决办法：**不用管道捕获**，改用 `System.Diagnostics.ProcessStartInfo` 重定向
stdout/stderr 读原始文本，再 `WaitForExit()` 取 `ExitCode`。这样拿到的是干净的一行：

```
HowToCode: check-in unavailable: the gateway rejected that token for the check-in status
```

顺带一个坑：`$psi.EnvironmentVariables['X'] = 'y'` 在 Windows PowerShell 5.1 上会报
"无法对 Null 数组进行索引"。改成在父进程临时设置 `$env:...`（子进程启动时继承），
`finally` 再恢复，稳定可用。

## 7. 为什么不用 GUI 自动化

可行但更差：

- 网页后台已经下架了领取入口（官方明说 CLI only），没有按钮可点
- 模拟终端按键要处理 TUI 重绘、窗口焦点、DPI 缩放，脆弱且容易误触
- 调官方子命令是**有文档语义的接口**，上游改版时最多改一行正则

## 8. 上游改版怎么办

1. `howtocode --version` 看版本
2. `howtocode checkin --status` 手跑一次，看输出是否还匹配
3. 若文案变了：改 `checkin.ps1` 里的三处 `-match`（`needs a signed-in account` / `already claimed today` / `not claimed yet today` / `claimed +\$`）
4. 若子命令被移除：`howtocode --help` 或翻 `dist/main.js` 里的 `u[0]===` 分支

欢迎提 issue 附上 `howtocode --version` 和脱敏后的输出。
