# Changelog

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
