# howtofix-daily-checkin

> Windows 一键领取 HowToFix（howtofix.id）账号的每日 $5 额度。
> **非官方工具**：只调用官方 CLI `howtocode` 的 `checkin` 子命令，不模拟网页点击、不抓接口、不存你的 token。

每天双击一次桌面图标，看到 `签到成功！今日额度 +$5.00 已到账` 就好了。

[English](README.en.md)

---

## 为什么需要它

HowToFix 的每日额度是**只能通过 CLI 领**的——官方 README 写得很明确：

> **CLI only.** The web dashboard no longer offers the claim; it reports the feature as unavailable.

也就是说：网页后台没有签到按钮，你必须打开 `howtocode` 这个终端 Agent，让它启动时自己去领。对只想要额度、不想每天开终端的人来说很别扭。

本项目的做法是：直接用官方提供的命令行入口 `howtocode checkin`，把"检查环境 → 装依赖 → 查状态 → 领取 → 打印结果"串成一次双击。

## 原理

```
双击快捷方式
   └─ checkin.ps1
        ├─ 1. 检查 Node.js >= 22.19
        ├─ 2. 检查 howtocode，未安装则 npm install -g（失败自动换国内镜像）
        ├─ 3. howtocode checkin --status   查今天签没签
        └─ 4. howtocode checkin            没签就领，解析 +$5.00
```

- 领奖动作由**官方 CLI 自己**完成，脚本只是调用它并解释输出
- 不接触登录态：token 存在 `~/.howtocode/agent/auth.json`，由 CLI 管理，脚本只读它的输出
- 没有模拟点击、没有伪造请求、没有绕过风控

## 快速开始

**要求**：Windows 10/11、Node.js ≥ 22.19、一个 howtofix.id 账号

```powershell
git clone https://github.com/LiuLi-Kuang/howtofix-daily-checkin.git
cd howtofix-daily-checkin
.\install.cmd
```

`install.cmd` 会把脚本装到 `%USERPROFILE%\howtofix-checkin`，并在桌面建好「一键签到」快捷方式。

想装到别的盘（比如 `I:\一键签到`）：

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Target "I:\一键签到"
```

不想建快捷方式加 `-NoShortcut`。

### 首次使用（只需一次）

1. 打开 <https://howtofix.id> 注册 / 登录（支持 Google 账号）
2. 打开 <https://howtofix.id/keys> 建一个 token（`sk-` 开头）
3. 双击「一键签到」→ 提示未连接账号时按 **Y**
4. 浏览器会打开授权页，点 Approve；同时在弹出的 `howtocode` 窗口里输入
   ```
   /connect sk-你的token
   ```
5. 看到 `connected ... — N models available` 就成功了，关掉窗口

之后每天双击即可，不用再操作。**注意：新账号注册满 1 小时才能领第一次**，这是服务端规则，不是脚本问题。

## 额度规则（实测）

| 项目 | 数值 |
| --- | --- |
| 注册赠送 | $50 |
| 每日签到 | +$5（每天一次，按服务端日期） |
| 首日合计 | $55 |
| 领取入口 | 仅 CLI（网页后台已下架该功能） |
| 冷却 | 账号需注册满 1 小时 |

余额和今日用量可在 `howtocode` 里输入 `/usage` 查看。

## 目录结构

```
checkin.ps1          主逻辑（UTF-8 BOM，PowerShell 5.1 兼容）
checkin.cmd          双击入口 · 签到
status.cmd           双击入口 · 只查状态
make-shortcut.ps1    重建桌面快捷方式
install.ps1/.cmd     一键安装（复制 + 建快捷方式）
docs/HOW-IT-WORKS.md 技术说明：为什么这样调 CLI、踩过的坑
```

运行后会在脚本目录下生成 `logs\YYYY-MM.log`，按月份记录每次结果。

## 参数与退出码

```powershell
powershell -ExecutionPolicy Bypass -File checkin.ps1 [-StatusOnly] [-NoPause] [-Help]
```

| 退出码 | 含义 |
| --- | --- |
| 0 | 正常（含"今天已签""账号未满 1 小时"这类非错误情况） |
| 2 | 未安装 Node.js 或版本低于 22.19 |
| 3 | howtocode 安装失败 |
| 4 | 无法识别签到状态 |
| 5 | 领取失败 |

计划任务里调用建议加 `-NoPause`，避免卡在"按回车关闭"。

## 常见问题

**提示「没找到 Node.js」/ 版本太低**
装 Node.js 22.19+ 即可，脚本会自动打开下载页。装完重开窗口再双击。

**安装 howtocode 失败**
多为网络问题。脚本会自动换 `registry.npmmirror.com` 重试一次。仍失败可手动：
```powershell
npm install -g howtocode --registry=https://registry.npmmirror.com
```

**提示「账号还不满 1 小时」**
服务端规则，等一小时再领，额度不会丢。

**提示「今天已经签过了」**
正常。一个账号一天只发一次，按服务端日期算。

**领取失败 / token 无效**
在 `howtocode` 里重新执行 `/connect sk-你的token`，再双击。

**双击窗口一闪就没了**
改用同目录的 `checkin.cmd` 双击，能看到完整报错。

**为什么快捷方式指向 powershell.exe 而不是 .cmd？**
部分机器的执行策略会拦 `.cmd → powershell` 这条链，直接指向 `powershell.exe -File` 更稳。

## 安全与免责

- 本项目**不保存**你的 token，也不改系统设置、不写开机自启
- 额度与账号由第三方服务 howtofix.id 提供；活动规则、可用模型随时可能调整，**不是官方 API 的稳定福利**，不建议用于生产
- 你的请求都会经过 howtofix.id 的服务器，token 等同密码，不要外发
- 本项目与 HowToFix / HowToCode 官方无关，属社区整理；上游若调整命令，脚本可能失效

## 上游

- CLI 包：[`howtocode`](https://www.npmjs.com/package/howtocode)（`howtocode@0.8.1`，`bin` 指向 `dist/main.js`）
- 服务站点：<https://howtofix.id>

## License

[MIT](LICENSE) © 2026 LiuLi-Kuang
