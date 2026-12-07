# howtofix-daily-checkin

> Windows 一键领取 HowToFix（howtofix.id）账号的每日 $5 额度，**支持多个账号一次领完**。
> **非官方工具**：只调用官方 CLI `howtocode` 的 `checkin` 子命令，不模拟网页点击、不抓接口、不把 token 发到别处。

每天双击一次桌面图标，看到汇总表里每个账号都「领取成功」就好了。

[English](README.en.md)

---

## 为什么需要它

HowToFix 的每日额度是**只能通过 CLI 领**的——官方 README 写得很明确：

> **CLI only.** The web dashboard no longer offers the claim; it reports the feature as unavailable.

也就是说：网页后台没有签到按钮，你必须打开 `howtocode` 这个终端 Agent，让它启动时自己去领。对只想要额度、不想每天开终端的人来说很别扭。

本项目的做法是：直接用官方提供的命令行入口 `howtocode checkin`，把"检查环境 → 装依赖 → 查状态 → 领取 → 汇总"串成一次双击，并且支持多个账号。

## 原理

```
双击快捷方式
   └─ checkin.ps1
        ├─ 1. 检查 Node.js >= 22.19、howtocode（未装则 npm install -g）
        ├─ 2. 遍历 accounts\ 下的每个账号
        │      ├─ HOWTOCODE_CODING_AGENT_DIR = accounts\<名字>
        │      ├─ howtocode checkin --status   查今天签没签
        │      └─ howtocode checkin            没签就领，解析 +$5.00
        └─ 3. 输出汇总表（每行一个账号 + 本次合计）
```

- 领奖动作由**官方 CLI 自己**完成，脚本只是调用它并解释输出
- 不接触登录态：每个账号的 token 存在 `accounts\<名字>\auth.json`，由 CLI 使用，脚本只读它的输出
- 没有模拟点击、没有伪造请求、没有绕过风控

### 多账号是怎么隔离的

`howtocode` 默认只认一个登录态（`~/.howtocode/agent/auth.json`），但支持用环境变量 `HOWTOCODE_CODING_AGENT_DIR` 指定"从哪个目录读登录态"。所以：

```
accounts\
├─ 我\auth.json        {"howtocode":{"type":"api_key","key":"sk-..."}}
├─ 爸爸\auth.json      {"howtocode":{"type":"api_key","key":"sk-..."}}
└─ 妈妈\auth.json      {"howtocode":{"type":"api_key","key":"sk-..."}}
```

脚本对每个目录设一次该环境变量、跑一次 `checkin`，账号之间完全互不影响（会话、模型缓存也都分开放）。

## 快速开始

**要求**：Windows 10/11、Node.js ≥ 22.19、每个账号一个 howtofix.id 账号

```powershell
git clone https://github.com/LiuLi-Kuang/howtofix-daily-checkin.git
cd howtofix-daily-checkin
.\install.cmd
```

`install.cmd` 会把脚本装到 `%USERPROFILE%\howtofix-checkin`，建好桌面「一键签到」快捷方式和 `accounts\` 目录。

想装到别的盘（比如 `I:\一键签到`）：

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Target "I:\一键签到"
```

不想建快捷方式加 `-NoShortcut`。

### 添加账号（每个账号一次）

双击 **`add-account.cmd`**，按提示：

1. 输入一个名字（如 `我` / `爸爸` / `妈妈`）
2. **用这个账号**登录 <https://howtofix.id>，打开 <https://howtofix.id/keys> 创建一个 token（`sk-` 开头）
3. 粘贴 token（输入时不显示），脚本会立刻验证并告诉你这个账号今天签没签

有几个账号就重复几次。加完双击「一键签到」，就会一次领完。

> token 是**每个账号各自**的。如果复制的是别的账号的 token，加进去后状态会和预期不符——用 `-Remove` 删掉重加即可。

### 如果已经在 `howtocode` 里 `/connect` 过

直接双击「一键签到」即可：脚本会把 `~\.howtocode\agent` 里的登录态自动迁移成名为「主账号」的账号，之后照常多账号使用。

新账号注册满 1 小时才能领第一次，这是服务端规则，不是脚本问题。

## 多账号命令

```powershell
# 添加 / 更新账号（名字留空则提示输入）
powershell -ExecutionPolicy Bypass -File checkin.ps1 -Add "爸爸"

# 删除账号（只删本地目录，不影响账号本身）
powershell -ExecutionPolicy Bypass -File checkin.ps1 -Remove "爸爸"

# 列出已添加的账号（离线，不联网）
powershell -ExecutionPolicy Bypass -File checkin.ps1 -List
```

## 额度规则（实测）

| 项目 | 数值 |
| --- | --- |
| 注册赠送 | $50 / 账号 |
| 每日签到 | +$5（每账号每天一次，按服务端日期） |
| 首日合计 | $55 / 账号 |
| 领取入口 | 仅 CLI（网页后台已下架该功能） |
| 冷却 | 账号需注册满 1 小时 |

余额和今日用量可在 `howtocode` 里输入 `/usage` 查看（用哪个账号的 token 就显示哪个账号）。

## 目录结构

```
checkin.ps1          主逻辑（UTF-8 BOM，PowerShell 5.1 兼容）
checkin.cmd          双击入口 · 逐个领取
status.cmd           双击入口 · 只查状态
add-account.cmd      双击入口 · 添加账号
make-shortcut.ps1    重建桌面快捷方式
install.ps1/.cmd     一键安装（复制 + 建快捷方式 + accounts 目录）
docs/HOW-IT-WORKS.md 技术说明：为什么这样调 CLI、踩过的坑
accounts\<名字>\      每个账号一个目录（内含 auth.json，已加入 .gitignore）
logs\YYYY-MM.log     运行日志，按月份
```

## 参数与退出码

```powershell
powershell -ExecutionPolicy Bypass -File checkin.ps1 [-StatusOnly] [-NoPause] [-Help] [-Add 名字] [-Remove 名字] [-List]
```

| 退出码 | 含义 |
| --- | --- |
| 0 | 正常（含"今日已签""账号未满 1 小时"这类非错误情况） |
| 2 | 未安装 Node.js 或版本低于 22.19 |
| 3 | howtocode 安装失败 |
| 4 | 有账号状态无法识别 |
| 5 | 至少一个账号领取失败（token 被拒绝也计入） |

计划任务里调用建议加 `-NoPause`，避免卡在"按回车关闭"。

## 常见问题

**多个账号会被平台判定为异常吗？**
多账号、同一出口 IP、同一时刻领取，确实是风控容易识别的特征。本项目只做"用各自的 token 各领各的"，不代注册、不绕过验证。请只用于你自己或家人的真实账号，别用来批量刷额度。

**token 从哪来？**
每个账号登录后到 <https://howtofix.id/keys> 创建。它是 `sk-` 开头的长字符串，等同密码，别外发、别提交到 Git（`accounts/` 已在 `.gitignore` 里）。

**提示「没找到 Node.js」/ 版本太低**
装 Node.js 22.19+ 即可，脚本会自动打开下载页。装完重开窗口再双击。

**安装 howtocode 失败**
多为网络问题。脚本会自动换 `registry.npmmirror.com` 重试一次。仍失败可手动：
```powershell
npm install -g howtocode --registry=https://registry.npmmirror.com
```

**某个账号显示「token 被拒绝」**
该 token 失效或复制不全。重新到该账号的 `/keys` 复制，双击 `add-account.cmd` 用同名覆盖。

**提示「账号还不满 1 小时」**
服务端规则，等一小时再领，额度不会丢。

**提示「今天已经签过了」**
正常。一个账号一天只发一次，按服务端日期算。

**双击窗口一闪就没了**
改用同目录的 `checkin.cmd` 双击，能看到完整报错。

**为什么快捷方式指向 powershell.exe 而不是 .cmd？**
部分机器的执行策略会拦 `.cmd → powershell` 这条链，直接指向 `powershell.exe -File` 更稳。

## 安全与免责

- 本项目**不外传**你的 token，也不改系统设置、不写开机自启；token 只落在本机 `accounts\` 目录
- 额度与账号由第三方服务 howtofix.id 提供；活动规则、可用模型随时可能调整，**不是官方 API 的稳定福利**，不建议用于生产
- 你的请求都会经过 howtofix.id 的服务器，token 等同密码，不要外发
- 本项目与 HowToFix / HowToCode 官方无关，属社区整理；上游若调整命令，脚本可能失效

## 上游

- CLI 包：[`howtocode`](https://www.npmjs.com/package/howtocode)（`howtocode@0.8.1`，`bin` 指向 `dist/main.js`）
- 服务站点：<https://howtofix.id>

## License

[MIT](LICENSE) © 2026 LiuLi-Kuang
