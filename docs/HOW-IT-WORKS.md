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
| `~/.howtocode/agent/auth.json` | `{"howtocode": {...}}`，含 `accessToken` |
| `~/.howtocode/agent/models.json` | 账号可用的模型目录（`/connect` 后写入） |
| `~/.howtocode/agent/settings.json` | 空闲超时、欢迎页是否看过等 |
| `~/.howtocode/agent/sessions/` | 会话 JSONL |
| `~/.howtocode/agent/connect-url.txt` | 上一次 OAuth 授权链接 |

脚本**只读 CLI 的 stdout/stderr，不解析 auth.json、不打印 token**。所以换 token、换账号都不需要改脚本。

## 5. 为什么不用 GUI 自动化

可行但更差：

- 网页后台已经下架了领取入口（官方明说 CLI only），没有按钮可点
- 模拟终端按键要处理 TUI 重绘、窗口焦点、DPI 缩放，脆弱且容易误触
- 调官方子命令是**有文档语义的接口**，上游改版时最多改一行正则

## 6. 上游改版怎么办

1. `howtocode --version` 看版本
2. `howtocode checkin --status` 手跑一次，看输出是否还匹配
3. 若文案变了：改 `checkin.ps1` 里的三处 `-match`（`needs a signed-in account` / `already claimed today` / `not claimed yet today` / `claimed +\$`）
4. 若子命令被移除：`howtocode --help` 或翻 `dist/main.js` 里的 `u[0]===` 分支

欢迎提 issue 附上 `howtocode --version` 和脱敏后的输出。
