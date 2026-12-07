# howtofix-daily-checkin

> One double-click on Windows to claim the daily **$5** credit of your HowToFix (howtofix.id) account — **multiple accounts in one run**.
> **Unofficial tool**: it only calls the official CLI `howtocode` and its `checkin` subcommand — no web clicking, no API scraping, no token sent anywhere else.

Double-click the desktop icon once a day and check the summary table: every account should read "claimed".

[中文说明](README.md)

---

## Why this exists

HowToFix's daily credit can **only be claimed through the CLI**. The official README puts it plainly:

> **CLI only.** The web dashboard no longer offers the claim; it reports the feature as unavailable.

In other words, there is no claim button on the web dashboard: you are expected to launch the `howtocode` terminal agent and let it claim on startup. That is awkward if all you want is the credit without opening a terminal every day.

This project wires the official command-line entry point into a single double-click: check environment → install dependency → check status → claim → summarize. Multiple accounts are supported.

## How it works

```
Double-click the shortcut
   └─ checkin.ps1
        ├─ 1. Verify Node.js >= 22.19 and howtocode (npm install -g if missing)
        ├─ 2. For each account under accounts\
        │      ├─ HOWTOCODE_CODING_AGENT_DIR = accounts\<name>
        │      ├─ howtocode checkin --status   → claimed today?
        │      └─ howtocode checkin            → claim it, parse "+$5.00"
        └─ 3. Print a summary table (one row per account + total)
```

- The claim itself is performed by the **official CLI**; the script only invokes it and interprets the output
- It never touches your login state: each account's token lives in `accounts\<name>\auth.json`, is used by the CLI, and the script only reads CLI output
- No simulated clicks, no forged requests, no attempts to bypass anti-abuse rules

### How accounts are isolated

`howtocode` normally keeps a single login (`~/.howtocode/agent/auth.json`), but it honours the `HOWTOCODE_CODING_AGENT_DIR` environment variable to choose which directory to read the login from. Therefore:

```
accounts\
├─ me\auth.json       {"howtocode":{"type":"api_key","key":"sk-..."}}
├─ dad\auth.json      {"howtocode":{"type":"api_key","key":"sk-..."}}
└─ mom\auth.json      {"howtocode":{"type":"api_key","key":"sk-..."}}
```

For every directory the script sets that variable once and runs `checkin` once. Accounts never interfere with each other (sessions and model caches are stored separately too).

## Quick start

**Requirements**: Windows 10/11, Node.js >= 22.19, one howtofix.id account per person

```powershell
git clone https://github.com/LiuLi-Kuang/howtofix-daily-checkin.git
cd howtofix-daily-checkin
.\install.cmd
```

`install.cmd` installs the scripts to `%USERPROFILE%\howtofix-checkin` and creates the desktop shortcut plus an `accounts\` directory.

Install somewhere else (for example `I:\一键签到`):

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Target "I:\一键签到"
```

Add `-NoShortcut` to skip creating the shortcut.

### Add an account (once per account)

Double-click **`add-account.cmd`** and follow the prompts:

1. Give it a name (`me`, `dad`, `mom`, ...)
2. **Sign in as that account** at <https://howtofix.id>, then open <https://howtofix.id/keys> and create a token (starts with `sk-`)
3. Paste the token (input is hidden); the script validates it immediately and reports whether that account has already claimed today

Repeat for each account, then double-click the main shortcut to claim them all at once.

> Tokens are **per account**. If you paste another account's token, the reported status will not match your expectation — remove it with `-Remove` and add it again.

### Already used `/connect` inside `howtocode`?

Just double-click the shortcut: the script migrates the login in `~\.howtocode\agent` into an account named `主账号` (main account), and multi-account mode keeps working.

A new account must be at least 1 hour old before its first claim — that is a server-side rule, not a bug in this script.

## Multi-account commands

```powershell
# Add or update an account (omit the name to be prompted)
powershell -ExecutionPolicy Bypass -File checkin.ps1 -Add "dad"

# Remove an account (local directory only; the account itself is untouched)
powershell -ExecutionPolicy Bypass -File checkin.ps1 -Remove "dad"

# List configured accounts (offline, no network)
powershell -ExecutionPolicy Bypass -File checkin.ps1 -List
```

## Credit rules (observed)

| Item | Value |
| --- | --- |
| Sign-up grant | $50 per account |
| Daily check-in | +$5 (once per account per day, server-side date) |
| Total on day one | $55 per account |
| Claim entry point | CLI only (removed from the web dashboard) |
| Cooldown | account must be at least 1 hour old |

Check the balance and today's usage with `/usage` inside `howtocode` (whichever account's token you loaded, that is the account shown).

## Layout

```
checkin.ps1          main logic (UTF-8 BOM, PowerShell 5.1 compatible)
checkin.cmd          double-click entry · claim all accounts
status.cmd           double-click entry · status only
add-account.cmd      double-click entry · add an account
make-shortcut.ps1    rebuild the desktop shortcut
install.ps1/.cmd     one-step install (copy + shortcut + accounts dir)
docs/HOW-IT-WORKS.md technical notes: why the CLI, pitfalls found along the way
accounts\<name>\     one directory per account (holds auth.json; gitignored)
logs\YYYY-MM.log     run log, one file per month
```

## Parameters and exit codes

```powershell
powershell -ExecutionPolicy Bypass -File checkin.ps1 [-StatusOnly] [-NoPause] [-Help] [-Add name] [-Remove name] [-List]
```

| Exit code | Meaning |
| --- | --- |
| 0 | OK (includes "already claimed today" and "account younger than 1 hour") |
| 2 | Node.js missing or older than 22.19 |
| 3 | howtocode installation failed |
| 4 | Some account's status could not be recognized |
| 5 | At least one account failed to claim (rejected token counts) |

When calling it from a scheduled task, add `-NoPause` so it does not wait for a keypress.

## FAQ

**Will multiple accounts look suspicious to the platform?**
Multiple accounts claiming from the same egress IP at the same moment is exactly what anti-abuse rules look for. This project only claims "each account with its own token" — it does not register accounts for you and does not bypass any verification. Use it only for your own or your family's real accounts, not for farming credits at scale.

**Where do tokens come from?**
Create one per account at <https://howtofix.id/keys> after signing in. It is a long `sk-` string equivalent to a password — never share it, never commit it (`accounts/` is gitignored).

**"Node.js not found" / version too old**
Install Node.js 22.19+; the script opens the download page for you. Reopen the window and try again.

**howtocode installation fails**
Usually a network issue. The script retries once against `registry.npmmirror.com`. If it still fails:
```powershell
npm install -g howtocode --registry=https://registry.npmmirror.com
```

**An account shows "token rejected"**
That token is invalid or was copied incompletely. Copy it again from that account's `/keys` and run `add-account.cmd` with the same name to overwrite.

**"Account is younger than 1 hour"**
Server-side rule. Wait an hour; the credit is not lost.

**"Already claimed today"**
Expected. One claim per account per day, based on the server's date.

**The window flashes and closes**
Run `checkin.cmd` from the same folder instead — you will see the full error.

**Why does the shortcut point to powershell.exe instead of the .cmd file?**
On some machines the execution policy blocks the `.cmd → powershell` chain; calling `powershell.exe -File` directly is more reliable.

## Security and disclaimer

- This project **never sends** your token anywhere else, does not modify system settings, and does not register itself at startup; tokens stay in the local `accounts\` directory
- Credits and accounts belong to the third-party service howtofix.id; promotions and available models can change at any time — **this is not a stable entitlement of an official API** and is not intended for production use
- All your requests go through howtofix.id's servers; treat the token like a password and never share it
- This project is not affiliated with HowToFix / HowToCode; it is a community wrapper, and it may break if upstream changes its CLI

## Upstream

- CLI package: [`howtocode`](https://www.npmjs.com/package/howtocode) (`howtocode@0.8.1`, `bin` points to `dist/main.js`)
- Service site: <https://howtofix.id>

## License

[MIT](LICENSE) © 2026 LiuLi-Kuang
