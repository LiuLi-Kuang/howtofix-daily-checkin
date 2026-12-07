# Changelog

## 1.1.0 - 2026-12-08

支持多账号：一次双击领完自己 + 家人的账号。

- 新增 `accounts\<名字>\auth.json` 账号目录，用 `HOWTOCODE_CODING_AGENT_DIR` 隔离登录态，账号之间互不影响
- 新增 `add-account.cmd`：输入名字 + 粘贴该账号 token，自动验证后保存
- 新增 `-Add` / `-Remove` / `-List` 三个参数，可脚本化管理账号
- 主流程改为遍历账号：逐个查状态、逐个领取，最后输出汇总表（每行一个账号 + 本次合计）
- 单账号失败不影响其它账号；退出码 5 = 至少一个账号失败，4 = 有账号状态无法识别
- 自动迁移：原来 `~\.howtocode\agent` 里的登录态，首次运行会变成账号「主账号」
- 修复：PowerShell 会把 CLI 的 stderr 折行加装饰（`rejected that token` 被拆成 `toke n`），改用 ProcessStartInfo 直接读原始输出
- `install.ps1` 会一并创建 `accounts` 目录；`.gitignore` 排除 `accounts/`，避免 token 进仓库

## 1.0.0 - 2026-12-08

首个公开版本。

- `checkin.ps1`：检查 Node / 安装 howtocode / 查询状态 / 领取额度 全流程
- 识别官方 CLI 的四类返回：未登录、今日已签、可领取、领取失败
- 针对「账号需注册满 1 小时」给出明确提示，不误报为失败
- `install.ps1`：一条命令安装到本地目录并创建桌面快捷方式
- `status.cmd`：只查状态，不领取
- `-NoPause` / `-StatusOnly` / `-Help` 参数，便于挂计划任务
- `docs/HOW-IT-WORKS.md`：记录官方子命令、返回文案、npm 双垫片的坑
- `README.en.md`：英文说明，方便非中文用户
