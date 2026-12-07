# howtofix-daily-checkin

> One double-click on Windows to claim the daily **$5** credit of your HowToFix (howtofix.id) account.
> **Unofficial tool**: it only calls the official CLI `howtocode` and its `checkin` subcommand — no web clicking, no API scraping, no token storage.

Double-click the desktop icon once a day and wait for `签到成功！今日额度 +$5.00 已到账` (daily credit claimed).

[中文说明](README.md)

---

## Why this exists

HowToFix's daily credit can **only be claimed through the CLI**. The official README puts it plainly:

> **CLI only.** The web dashboard no longer offers the claim; it reports the feature as unavailable.

In other words, there is no claim button on the web dashboard: you are expected to launch the `howtocode` terminal agent and let it claim on startup. That is awkward if all you want is the credit without opening a terminal every day.

This project wires the official command-line entry point into a single double-click: check environment → install dependency → check status → claim → print result.

## How it works

```
Double-click the shortcut
   └─ checkin.ps1
        ├─ 1. Verify Node.js >= 22.19
        ├─ 2. Verify howtocode, otherwise npm install -g (falls back to a China mirror)
        ├─ 3. howtocode checkin --status   → was today claimed?
        └─ 4. howtocode checkin            → claim it, parse "+$5.00"
```

- The claim itself is performed by the **official CLI**; the script only invokes it and interprets the output
- It never touches your login state: the token lives in `~/.howtocode/agent/auth.json`, is managed by the CLI, and the script only reads CLI output
- No simulated clicks, no forged requests, no attempts to bypass anti-abuse rules

## Quick start

**Requirements**: Windows 10/11, Node.js >= 22.19, a howtofix.id account

```powershell
git clone https://github.com/LiuLi-Kuang/howtofix-daily-checkin.git
cd howtofix-daily-checkin
.\install.cmd
```

`install.cmd` installs the scripts to `%USERPROFILE%\howtofix-checkin` and creates a desktop shortcut.

Install somewhere else (for example `I:\一键签到`):

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Target "I:\一键签到"
```

Add `-NoShortcut` to skip creating the shortcut.

### First run (once only)

1. Open <https://howtofix.id> and sign up / sign in (Google accounts are supported)
2. Open <https://howtofix.id/keys> and create a token (starts with `sk-`)
3. Double-click the shortcut; when it reports that no account is connected, press **Y**
4. The browser opens the authorization page — click **Approve**; meanwhile, in the `howtocode` window that pops up, enter
   ```
   /connect sk-your-token
   ```
5. Once you see `connected ... — N models available`, you are done — close the window

After that, one double-click per day is enough. **Note: a new account must be at least 1 hour old before the first claim** — that is a server-side rule, not a bug in this script.

## Credit rules (observed)

| Item | Value |
| --- | --- |
| Sign-up grant | $50 |
| Daily check-in | +$5 (once per day, server-side date) |
| Total on day one | $55 |
| Claim entry point | CLI only (removed from the web dashboard) |
| Cooldown | account must be at least 1 hour old |

Check your balance and today's usage with `/usage` inside `howtocode`.

## Layout

```
checkin.ps1          main logic (UTF-8 BOM, PowerShell 5.1 compatible)
checkin.cmd          double-click entry · claim
status.cmd           double-click entry · status only
make-shortcut.ps1    rebuild the desktop shortcut
install.ps1/.cmd     one-step install (copy + shortcut)
docs/HOW-IT-WORKS.md technical notes: why the CLI, pitfalls found along the way
```

Each run appends to `logs\YYYY-MM.log` next to the script, one file per month.

## Parameters and exit codes

```powershell
powershell -ExecutionPolicy Bypass -File checkin.ps1 [-StatusOnly] [-NoPause] [-Help]
```

| Exit code | Meaning |
| --- | --- |
| 0 | OK (includes "already claimed today" and "account younger than 1 hour") |
| 2 | Node.js missing or older than 22.19 |
| 3 | howtocode installation failed |
| 4 | Unrecognized status output |
| 5 | Claim failed |

When calling it from a scheduled task, add `-NoPause` so it does not wait for a keypress.

## FAQ

**"Node.js not found" / version too old**
Install Node.js 22.19+; the script opens the download page for you. Reopen the window and try again.

**howtocode installation fails**
Usually a network issue. The script retries once against `registry.npmmirror.com`. If it still fails:
```powershell
npm install -g howtocode --registry=https://registry.npmmirror.com
```

**"Account is younger than 1 hour"**
Server-side rule. Wait an hour; the credit is not lost.

**"Already claimed today"**
Expected. One claim per account per day, based on the server's date.

**Claim failed / invalid token**
Run `/connect sk-your-token` inside `howtocode` again, then double-click.

**The window flashes and closes**
Run `checkin.cmd` from the same folder instead — you will see the full error.

**Why does the shortcut point to powershell.exe instead of the .cmd file?**
On some machines the execution policy blocks the `.cmd → powershell` chain; calling `powershell.exe -File` directly is more reliable.

## Security and disclaimer

- This project **does not store** your token, does not modify system settings, and does not register itself at startup
- Credits and accounts belong to the third-party service howtofix.id; promotions and available models can change at any time — **this is not a stable entitlement of an official API** and is not intended for production use
- All your requests go through howtofix.id's servers; treat the token like a password and never share it
- This project is not affiliated with HowToFix / HowToCode; it is a community wrapper, and it may break if upstream changes its CLI

## Upstream

- CLI package: [`howtocode`](https://www.npmjs.com/package/howtocode) (`howtocode@0.8.1`, `bin` points to `dist/main.js`)
- Service site: <https://howtofix.id>

## License

[MIT](LICENSE) © 2026 LiuLi-Kuang
