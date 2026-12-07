<#
  HowToFix 每日签到助手（howtofix-checkin）
  非官方脚本：只调用官方 CLI howtocode 的 checkin 子命令，不模拟网页、不抓接口。

  依赖：Node.js >= 22.19、howtocode（npm install -g howtocode）
  用法：
    双击 checkin.cmd            逐个领取所有账号的今日额度
    双击 status.cmd             只看每个账号今天签没签
    双击 add-account.cmd        添加一个账号（粘贴该账号的 sk- token）
    powershell -ExecutionPolicy Bypass -File checkin.ps1 -Help

  参数：
    -StatusOnly       只查询状态，不领取
    -NoPause          结束不等待按键（给计划任务/调试用）
    -Help             打印帮助后退出
    -Add "名字"        添加或更新一个账号（名字留空则提示输入）
    -Remove "名字"     删除一个账号（名字留空则提示输入）
    -List             列出已添加的账号（离线，不联网）

  退出码：
    0 正常（含"今天已签""账号未满 1 小时"等非错误情况）
    2 Node.js 缺失或版本低于 22.19
    3 howtocode 安装失败
    4 无法识别签到状态
    5 至少一个账号领取失败
#>
param(
    [switch]$StatusOnly,
    [switch]$NoPause,
    [switch]$Help,
    [string]$Add,
    [string]$Remove,
    [switch]$List
)

$Script:Version = '1.1.0'
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(936) } catch {}

$Root        = Split-Path -Parent $MyInvocation.MyCommand.Path
$LogDir      = Join-Path $Root 'logs'
$AccountsDir = Join-Path $Root 'accounts'
if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$LogFile = Join-Path $LogDir ((Get-Date).ToString('yyyy-MM') + '.log')
$Need    = [version]'22.19.0'

$ActionAdd    = $PSBoundParameters.ContainsKey('Add')
$ActionRemove = $PSBoundParameters.ContainsKey('Remove')

# ============================================================
# 通用工具
# ============================================================

function Flat {
    param([string]$Text)
    $x = ($Text -replace '\s+', ' ').Trim()
    if ($x.Length -gt 260) { $x = $x.Substring(0, 260) + '...' }
    return $x
}

function Write-Log {
    param([string]$Text)
    try {
        $line = '[{0}] {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Text
        Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
    } catch {}
}

function Say {
    param([string]$Text = '', [string]$Color = 'Gray')
    if ($Text -eq '') { Write-Host ' ' -ForegroundColor $Color } else { Write-Host $Text -ForegroundColor $Color }
}

function Head {
    Clear-Host
    Say ''
    Say '  ==================================================' 'DarkGray'
    Say ('    HowToFix 每日 $5 额度 · 一键签到   v' + $Script:Version) 'White'
    Say '  ==================================================' 'DarkGray'
    Say ''
}

function Finish {
    param([int]$Code = 0)
    Say ''
    Say '  --------------------------------------------------' 'DarkGray'
    if (-not $NoPause) { [void](Read-Host '  按回车键关闭窗口') }
    exit $Code
}

# 中英文混排时按显示宽度补空格（CJK 记 2 列），让汇总表对齐
function DispWidth {
    param([string]$s)
    $w = 0
    foreach ($ch in $s.ToCharArray()) {
        $c = [int]$ch
        if (($c -ge 0x1100 -and $c -le 0x115F) -or
            ($c -ge 0x2E80 -and $c -le 0xA4CF) -or
            ($c -ge 0xAC00 -and $c -le 0xD7A3) -or
            ($c -ge 0xF900 -and $c -le 0xFAFF) -or
            ($c -ge 0xFE30 -and $c -le 0xFE6F) -or
            ($c -ge 0xFF00 -and $c -le 0xFF60) -or
            ($c -ge 0xFFE0 -and $c -le 0xFFE6)) { $w += 2 } else { $w += 1 }
    }
    return $w
}

function PadR {
    param([string]$s, [int]$w)
    $pad = $w - (DispWidth $s)
    if ($pad -lt 0) { $pad = 0 }
    return $s + (' ' * $pad)
}

function Get-Amount {
    param([string]$Text)
    if ($Text -match '\$([0-9]+(?:\.[0-9]+)?)') { return $Matches[1] }
    return ''
}

# ============================================================
# 环境
# ============================================================

function Get-NpmCmd {
    $c = Get-Command npm.cmd -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $c = Get-Command npm -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    return $null
}

function Resolve-HowToCode {
    # 优先用 .cmd 入口：npm 同时生成 .ps1 垫片，走 .ps1 会受执行策略影响
    foreach ($n in @('howtocode.cmd', 'howtocode.exe', 'howtocode.bat')) {
        $c = Get-Command $n -ErrorAction SilentlyContinue
        if ($c) { return $c.Source }
    }
    $npm = Get-NpmCmd
    if (-not $npm) { return $null }
    $prefix = ''
    try { $prefix = (& $npm config get prefix 2>$null | Out-String).Trim() } catch {}
    if (-not $prefix) { return $null }
    $cands = @(
        (Join-Path $prefix 'howtocode.cmd'),
        (Join-Path (Join-Path $prefix 'bin') 'howtocode.cmd')
    )
    foreach ($p in $cands) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    $c = Get-Command howtocode -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    foreach ($p in @((Join-Path $prefix 'howtocode'), (Join-Path (Join-Path $prefix 'bin') 'howtocode'))) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    return $null
}

function Resolve-CliScript {
    # 定位 howtocode 包里的 dist/main.js，用来直接 node 调用
    param([string]$Exe)
    $pfx = @()
    $npm = Get-NpmCmd
    if ($npm) { try { $pfx += (& $npm config get prefix 2>$null | Out-String).Trim() } catch {} }
    if ($Exe) {
        $d = Split-Path -Parent $Exe
        $pfx += $d
        $pfx += (Split-Path -Parent $d)
    }
    foreach ($p in $pfx) {
        if (-not $p) { continue }
        $m = Join-Path $p 'node_modules\howtocode\dist\main.js'
        if (Test-Path -LiteralPath $m) { return $m }
    }
    return $null
}

function Assert-Node {
    $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
    if (-not $nodeCmd) {
        Say '   × 没找到 Node.js，脚本无法继续。' 'Red'
        Say '     请先安装 Node.js 22.19 或更高版本，再重新运行：' 'Yellow'
        Say '     https://nodejs.org/zh-cn' 'Yellow'
        Write-Log 'FAIL: node not found'
        Start-Process 'https://nodejs.org/zh-cn'
        Finish 2
    }
    $raw = ''
    try { $raw = (& node --version 2>$null | Out-String).Trim() } catch {}
    $ver = $null
    try { $ver = [version]($raw.TrimStart('v', 'V')) } catch {}
    if (-not $ver -or $ver -lt $Need) {
        Say ('   × 当前 Node.js 版本：' + $raw + '，需要 22.19 或更高。') 'Red'
        Say '     请到官网下载 LTS 版覆盖安装：https://nodejs.org/zh-cn' 'Yellow'
        Write-Log ('FAIL: node version ' + $raw)
        Start-Process 'https://nodejs.org/zh-cn'
        Finish 2
    }
    Say ('   √ Node.js ' + $raw) 'Green'
    return $raw
}

function Ensure-HowToCode {
    $exe = Resolve-HowToCode
    if (-not $exe) {
        $npm = Get-NpmCmd
        if (-not $npm) {
            Say '   × 找不到 npm，Node.js 可能没装完整。' 'Red'
            Say '     重装 Node.js（含 npm）后再试：https://nodejs.org/zh-cn' 'Yellow'
            Write-Log 'FAIL: npm not found'
            Finish 2
        }
        Say '   尚未安装，正在安装 howtocode（首次需要联网，1~2 分钟）...' 'Yellow'
        Write-Log 'installing howtocode via official registry'
        & $npm install -g howtocode --no-audit --no-fund
        $exe = Resolve-HowToCode
        if (-not $exe) {
            Say '   官方源没装上，改用国内镜像重试 ...' 'Yellow'
            Write-Log 'installing howtocode via npmmirror'
            & $npm install -g howtocode --registry=https://registry.npmmirror.com --no-audit --no-fund
            $exe = Resolve-HowToCode
        }
        if (-not $exe) {
            Say '   × 安装失败。请检查网络或代理后重新运行本脚本。' 'Red'
            Say '     手动安装命令：npm install -g howtocode' 'Yellow'
            Write-Log 'FAIL: howtocode install failed'
            Finish 3
        }
    }
    $hcVer = ''
    try { $hcVer = (& $exe --version 2>$null | Out-String).Trim() } catch {}
    Say ('   √ howtocode ' + $hcVer) 'Green'
    $Script:CliJs = Resolve-CliScript $exe
    Write-Log ('howtocode=' + $exe + ' version=' + $hcVer + ' js=' + $Script:CliJs)
    return $exe
}

# ============================================================
# 账号存储
#   accounts\<名字>\auth.json  →  {"howtocode":{"type":"api_key","key":"sk-..."}}
#   通过 HOWTOCODE_CODING_AGENT_DIR 指向该目录，CLI 就只读这个账号的登录态
# ============================================================

function Get-DefaultAgentDir { return (Join-Path $env:USERPROFILE '.howtocode\agent') }

function Get-AccountDirs {
    if (-not (Test-Path -LiteralPath $AccountsDir)) { return @() }
    $d = Get-ChildItem -LiteralPath $AccountsDir -Directory -ErrorAction SilentlyContinue |
         Sort-Object Name | ForEach-Object { $_.FullName }
    if (-not $d) { return @() }
    return @($d)
}

function Read-TokenFile {
    param([string]$Dir)
    $p = Join-Path $Dir 'auth.json'
    if (-not (Test-Path -LiteralPath $p)) { return $null }
    try {
        $j = (Get-Content -LiteralPath $p -Raw -Encoding UTF8) | ConvertFrom-Json
    } catch { return $null }
    if ($j.howtocode -and $j.howtocode.key) { return [string]$j.howtocode.key }
    return $null
}

function Save-TokenFile {
    param([string]$Dir, [string]$Token)
    if (-not (Test-Path -LiteralPath $Dir)) { New-Item -ItemType Directory -Path $Dir -Force | Out-Null }
    $j = @{ howtocode = @{ type = 'api_key'; key = $Token } } | ConvertTo-Json -Depth 5
    # 不写 BOM：Node 的 JSON.parse 不认 BOM
    [System.IO.File]::WriteAllText((Join-Path $Dir 'auth.json'), $j + "`n", (New-Object System.Text.UTF8Encoding($false)))
}

function Clean-AccountName {
    param([string]$Name)
    $n = ($Name -replace '[\\/:*?"<>|]', '').Trim().Trim('.')
    if ($n.Length -gt 20) { $n = $n.Substring(0, 20).Trim() }
    return $n
}

function Invoke-ForAccount {
    param([string]$Exe, [string]$Dir, [switch]$Status)
    $argv = @('checkin')
    if ($Status) { $argv += '--status' }

    # 优先直接调 node + 包内 main.js：PowerShell 会把 .cmd 的 stderr 折行并加错误装饰，
    # 导致 "rejected that token" 被拆成 "toke n"，状态判断失效。
    if ($Script:CliJs) {
        $nodeExe = (Get-Command node -ErrorAction SilentlyContinue).Source
        if ($nodeExe) {
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName  = $nodeExe
            $psi.Arguments = '"' + $Script:CliJs + '" checkin' + $(if ($Status) { ' --status' } else { '' })
            $psi.UseShellExecute = $false
            $psi.RedirectStandardOutput = $true
            $psi.RedirectStandardError  = $true
            $psi.CreateNoWindow = $true
            $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
            $psi.StandardErrorEncoding  = [System.Text.Encoding]::UTF8
            # 子进程继承父进程环境变量：临时设置后再启动
            $old = $env:HOWTOCODE_CODING_AGENT_DIR
            $env:HOWTOCODE_CODING_AGENT_DIR = $Dir
            try {
                $p = [System.Diagnostics.Process]::Start($psi)
                $o = $p.StandardOutput.ReadToEnd()
                $e = $p.StandardError.ReadToEnd()
                $p.WaitForExit()
                $raw = (($o.TrimEnd()) + "`n" + ($e.TrimEnd())).Trim()
                return [pscustomobject]@{ Code = $p.ExitCode; Out = ($raw -replace '\s+', ' ') }
            } catch {
                return [pscustomobject]@{ Code = -1; Out = ('failed to start node: ' + $_.Exception.Message) }
            } finally {
                if ($null -eq $old) { Remove-Item Env:\HOWTOCODE_CODING_AGENT_DIR -ErrorAction SilentlyContinue }
                else { $env:HOWTOCODE_CODING_AGENT_DIR = $old }
            }
        }
    }

    # 兜底：走 CLI 垫片
    $old = $env:HOWTOCODE_CODING_AGENT_DIR
    $env:HOWTOCODE_CODING_AGENT_DIR = $Dir
    try {
        $raw  = (& $Exe @argv 2>&1 | Out-String)
        $code = $LASTEXITCODE
    } finally {
        if ($null -eq $old) { Remove-Item Env:\HOWTOCODE_CODING_AGENT_DIR -ErrorAction SilentlyContinue }
        else { $env:HOWTOCODE_CODING_AGENT_DIR = $old }
    }
    $raw = $raw -replace '\s+', ' '
    return [pscustomobject]@{ Code = $code; Out = $raw }
}

function Initialize-Accounts {
    # 从旧的单账号模式迁移：把 %USERPROFILE%\.howtocode\agent 的登录态复制成一个账号
    if ((Get-AccountDirs).Count -gt 0) { return }
    $def = Get-DefaultAgentDir
    $tok = Read-TokenFile $def
    if (-not $tok) { return }
    $target = Join-Path $AccountsDir '主账号'
    Save-TokenFile -Dir $target -Token $tok
    Write-Log 'migrated default account -> accounts\主账号'
}

function Show-AccountList {
    $dirs = Get-AccountDirs
    Say ('  已添加 ' + $dirs.Count + ' 个账号：') 'Cyan'
    Say ''
    if ($dirs.Count -eq 0) {
        Say '    （还没有）双击 add-account.cmd 添加' 'Yellow'
        return
    }
    Say ('   ' + (PadR '账号' 16) + (PadR 'token' 12) + '目录') 'DarkGray'
    foreach ($d in $dirs) {
        $name = Split-Path $d -Leaf
        $tok  = Read-TokenFile $d
        $tail = '（缺失）'
        if ($tok) {
            if ($tok.Length -gt 8) { $tail = '…' + $tok.Substring($tok.Length - 4) }
            else { $tail = '…' }
        }
        Say ('   ' + (PadR $name 16) + (PadR $tail 12) + 'accounts\' + $name) 'Gray'
    }
}

function Read-TokenMasked {
    $sec = Read-Host '  粘贴该账号的 token（输入不显示，回车确认）' -AsSecureString
    if (-not $sec) { return '' }
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    return ($plain -replace '\s', '').Trim()
}

function Add-OneAccount {
    param([string]$Exe, [string]$Name = '')

    if (-not $Name) {
        $Name = Read-Host '  给这个账号起个名字（如：我 / 爸爸 / 妈妈）'
    }
    $Name = Clean-AccountName $Name
    if (-not $Name) {
        Say '   × 名字不能为空。' 'Red'
        return $false
    }
    $dir = Join-Path $AccountsDir $Name
    if (Test-Path -LiteralPath $dir) {
        $ans = Read-Host ('  账号「' + $Name + '」已存在，覆盖它的 token 吗？(y/N)')
        if ($ans -ne 'y' -and $ans -ne 'Y') { Say '   已取消。' 'DarkGray'; return $false }
    }

    Say ''
    Say '  请用「这个账号」登录浏览器，然后取它自己的 token：' 'Cyan'
    Say '    1. 打开 https://howtofix.id 并用该账号登录（不是别的账号）' 'Gray'
    Say '    2. 打开 https://howtofix.id/keys 创建一个 token（sk- 开头）' 'Gray'
    Say '    3. 复制它，粘贴到下面' 'Gray'
    $open = Read-Host '  现在打开取 key 页面？(Y/n)'
    if ($open -ne 'n' -and $open -ne 'N') { Start-Process 'https://howtofix.id/keys' }

    $token = Read-TokenMasked
    if (-not $token) { Say '   × 没有输入 token，已取消。' 'Red'; return $false }
    if ($token -notmatch '^sk-') {
        Say '   ! 这个值不是 sk- 开头，可能复制错了（仍会尝试保存验证）。' 'Yellow'
    }

    Save-TokenFile -Dir $dir -Token $token
    Say ''
    Say '   正在验证 token ...' 'Yellow'
    $r = Invoke-ForAccount -Exe $Exe -Dir $dir -Status
    Write-Log ('add ' + $Name + ' validate: ' + (Flat $r.Out))

    if ($r.Out -match 'rejected that token|invalid|unauthor|not valid') {
        Remove-Item -LiteralPath (Join-Path $dir 'auth.json') -Force -ErrorAction SilentlyContinue
        Say '   × 网关拒绝了这个 token，已删除。' 'Red'
        Say '     确认是从该账号的 https://howtofix.id/keys 复制的完整 token。' 'Yellow'
        return $false
    }
    if ($r.Out -match 'needs a signed-in account') {
        Say '   × 没能读到刚保存的 token，请重试。' 'Red'
        return $false
    }
    if ($r.Out -match 'already claimed today') {
        $amt = Get-Amount $r.Out
        Say ('   √ 账号「' + $Name + '」可用，今天已签' + $(if ($amt) { '（+$' + $amt + '）' } else { '' })) 'Green'
        return $true
    }
    if ($r.Out -match 'not claimed yet today') {
        Say ('   √ 账号「' + $Name + '」可用，今天还没签') 'Green'
        return $true
    }
    Say '   ! token 已保存，但返回内容无法识别：' 'Yellow'
    Say ('     ' + $r.Out.Trim()) 'DarkGray'
    return $true
}

# ============================================================
# 主流程
# ============================================================

if ($Help) {
    Say ''
    Say ('  HowToFix 每日签到助手  v' + $Script:Version) 'White'
    Say '  非官方脚本，只调用官方 CLI howtocode 的 checkin 子命令。' 'DarkGray'
    Say ''
    Say '  用法：' 'Cyan'
    Say '    checkin.cmd                    逐个领取所有账号的今日额度' 'Gray'
    Say '    status.cmd                     只看每个账号今天签没签' 'Gray'
    Say '    add-account.cmd                添加一个账号' 'Gray'
    Say '    powershell -File checkin.ps1 -Add "爸爸"        添加/更新账号' 'Gray'
    Say '    powershell -File checkin.ps1 -Remove "爸爸"     删除账号' 'Gray'
    Say '    powershell -File checkin.ps1 -List              列出账号' 'Gray'
    Say ''
    Say '  多账号：每个账号一个独立目录 accounts\<名字>\auth.json，' 'Gray'
    Say '          通过 HOWTOCODE_CODING_AGENT_DIR 隔离，互不影响。' 'Gray'
    Say ''
    Say '  退出码：0 正常 / 2 Node 问题 / 3 安装失败 / 4 状态未知 / 5 有账号领取失败' 'Cyan'
    Say ''
    exit 0
}

try { $Host.UI.RawUI.WindowTitle = '一键签到 · HowToFix 每日额度' } catch {}
Head
Write-Log ('==== start | StatusOnly=' + $StatusOnly + ' | Add=' + $ActionAdd + ' | Remove=' + $ActionRemove + ' | List=' + $List + ' ====')

# ---------- 只列出账号（离线） ----------
if ($List) {
    Show-AccountList
    Finish 0
}

# ---------- 删除账号（离线） ----------
if ($ActionRemove) {
    $name = Clean-AccountName $Remove
    if (-not $name) { $name = Clean-AccountName (Read-Host '  要删除哪个账号？输入名字') }
    if (-not $name) { Say '   × 名字为空。' 'Red'; Finish 1 }
    $dir = Join-Path $AccountsDir $name
    if (-not (Test-Path -LiteralPath $dir)) {
        Say ('   × 没有找到账号「' + $name + '」。' ) 'Red'
        Show-AccountList
        Finish 1
    }
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Log ('removed account: ' + $name)
    Say ('   √ 已删除账号「' + $name + '」（只删本地目录，不影响账号本身）') 'Green'
    Finish 0
}

# ---------- 环境检查 ----------
Say '  [1/2] 检查运行环境 ...' 'Cyan'
[void](Assert-Node)
$exe = Ensure-HowToCode

# ---------- 添加账号 ----------
if ($ActionAdd) {
    Say ''
    Say '  [2/2] 添加账号' 'Cyan'
    Say ''
    if (Test-Path -LiteralPath (Get-DefaultAgentDir)) {
        $dtok = Read-TokenFile (Get-DefaultAgentDir)
        if ($dtok -and (Get-AccountDirs).Count -eq 0) {
            Initialize-Accounts
            Say '   已把默认登录态（~\.howtocode）迁移为账号「主账号」。' 'DarkGray'
        }
    }
    [void](Add-OneAccount -Exe $exe -Name $Add)
    Say ''
    Say '   提示：再双击 add-account.cmd 可以继续添加其它账号。' 'DarkGray'
    Show-AccountList
    Finish 0
}

# ---------- 签到 ----------
Initialize-Accounts
$accounts = Get-AccountDirs

if ($accounts.Count -eq 0) {
    Say ''
    Say '  ⚠ 还没有添加任何账号。' 'Yellow'
    Say ''
    Say '     每个账号需要单独加一次（约 1 分钟）：' 'Gray'
    Say '     1. 用该账号登录 https://howtofix.id' 'Gray'
    Say '     2. 打开 https://howtofix.id/keys，创建并复制 token（sk- 开头）' 'Gray'
    Say '     3. 双击 add-account.cmd，粘贴 token' 'Gray'
    Say ''
    Say '     加好之后，每天双击本脚本就会逐个领取。' 'Green'
    Say ''
    if (-not $StatusOnly) {
        $ans = Read-Host '  现在添加第一个账号？(Y/n)'
        if ($ans -ne 'n' -and $ans -ne 'N') {
            [void](Add-OneAccount -Exe $exe)
            Show-AccountList
        }
    }
    Finish 0
}

Say ''
Say ('  [2/2] 账号：' + $accounts.Count + ' 个' + $(if ($StatusOnly) { '（只查状态）' } else { '，逐个领取' })) 'Cyan'
Say ''

$results = @()
foreach ($dir in $accounts) {
    $name = Split-Path $dir -Leaf
    $tok  = Read-TokenFile $dir
    if (-not $tok) {
        $results += [pscustomobject]@{ Name = $name; Kind = 'NOAUTH'; Text = '未连接（缺 auth.json）'; Amount = '' }
        Say ('   · ' + (PadR $name 14) + '未连接（缺 auth.json）') 'Yellow'
        continue
    }

    $st = Invoke-ForAccount -Exe $exe -Dir $dir -Status
    Write-Log ('[' + $name + '] status: ' + (Flat $st.Out))

    if ($st.Out -match 'needs a signed-in account') {
        $results += [pscustomobject]@{ Name = $name; Kind = 'NOAUTH'; Text = '未连接（需重新添加）'; Amount = '' }
        Say ('   · ' + (PadR $name 14) + '未连接（需重新添加）') 'Yellow'
        continue
    }
    if ($st.Out -match 'rejected that token') {
        $results += [pscustomobject]@{ Name = $name; Kind = 'BAD'; Text = 'token 被拒绝'; Amount = '' }
        Say ('   · ' + (PadR $name 14) + 'token 被拒绝') 'Red'
        continue
    }
    if ($st.Out -match 'check-in is disabled') {
        $results += [pscustomobject]@{ Name = $name; Kind = 'FAIL'; Text = '签到功能已关闭'; Amount = '' }
        Say ('   · ' + (PadR $name 14) + '签到功能已关闭') 'Red'
        continue
    }

    if ($st.Out -match 'already claimed today') {
        $amt = Get-Amount $st.Out
        $results += [pscustomobject]@{ Name = $name; Kind = 'ALREADY'; Text = '今日已签'; Amount = $amt }
        Say ('   · ' + (PadR $name 14) + '今日已签' + $(if ($amt) { '（+$' + $amt + '）' } else { '' })) 'DarkGray'
        continue
    }

    if ($st.Out -notmatch 'not claimed yet today') {
        $results += [pscustomobject]@{ Name = $name; Kind = 'UNKNOWN'; Text = '状态无法识别'; Amount = '' }
        Say ('   · ' + (PadR $name 14) + '状态无法识别') 'Yellow'
        Write-Log ('[' + $name + '] WARN unknown status: ' + (Flat $st.Out))
        continue
    }

    if ($StatusOnly) {
        $results += [pscustomobject]@{ Name = $name; Kind = 'PENDING'; Text = '今天还没签'; Amount = '' }
        Say ('   · ' + (PadR $name 14) + '今天还没签') 'Yellow'
        continue
    }

    $ck = Invoke-ForAccount -Exe $exe -Dir $dir
    Write-Log ('[' + $name + '] claim: ' + (Flat $ck.Out) + ' | code=' + $ck.Code)

    if ($ck.Out -match 'claimed[^\$]*\$([0-9.]+)') {
        $amt = $Matches[1]
        $results += [pscustomobject]@{ Name = $name; Kind = 'OK'; Text = '领取成功'; Amount = $amt }
        Say ('   · ' + (PadR $name 14) + '领取成功  +$' + $amt) 'Green'
        continue
    }
    if ($ck.Out -match 'already claimed today') {
        $amt = Get-Amount $ck.Out
        $results += [pscustomobject]@{ Name = $name; Kind = 'ALREADY'; Text = '今日已签'; Amount = $amt }
        Say ('   · ' + (PadR $name 14) + '今日已签') 'DarkGray'
        continue
    }
    if ($ck.Out -match 'at least 1 hour old|1 hour old') {
        $results += [pscustomobject]@{ Name = $name; Kind = 'YOUNG'; Text = '未满 1 小时'; Amount = '' }
        Say ('   · ' + (PadR $name 14) + '未满 1 小时，稍后再试') 'Yellow'
        continue
    }

    $results += [pscustomobject]@{ Name = $name; Kind = 'FAIL'; Text = '领取失败'; Amount = '' }
    Say ('   · ' + (PadR $name 14) + '领取失败') 'Red'
    Say ('     ' + (Flat $ck.Out)) 'DarkGray'
}

# ---------- 汇总 ----------
$okSum = 0.0
foreach ($r in $results) {
    if ($r.Amount) { $okSum += [double]$r.Amount }
}
$badCount  = @($results | Where-Object { $_.Kind -eq 'FAIL' -or $_.Kind -eq 'BAD' }).Count
$unkCount  = @($results | Where-Object { $_.Kind -eq 'UNKNOWN' }).Count
$youngCount = @($results | Where-Object { $_.Kind -eq 'YOUNG' }).Count

Say ''
Say '  ==================================================' 'DarkGray'
Say ('   ' + (PadR '账号' 16) + (PadR '状态' 20) + '金额') 'DarkGray'
Say '  --------------------------------------------------' 'DarkGray'
foreach ($r in $results) {
    $amtText = '-'
    if ($r.Amount) { $amtText = '+$' + $r.Amount }
    $color = 'Gray'
    if ($r.Kind -eq 'OK') { $color = 'Green' }
    elseif ($r.Kind -eq 'ALREADY' -or $r.Kind -eq 'PENDING') { $color = 'DarkGray' }
    elseif ($r.Kind -eq 'YOUNG') { $color = 'Yellow' }
    elseif ($r.Kind -eq 'FAIL' -or $r.Kind -eq 'BAD') { $color = 'Red' }
    elseif ($r.Kind -eq 'NOAUTH') { $color = 'Yellow' }
    Say ('   ' + (PadR $r.Name 16) + (PadR $r.Text 20) + $amtText) $color
}
Say '  --------------------------------------------------' 'DarkGray'
Say ('   ' + $results.Count + ' 个账号，本次合计 +$' + [string]::Format('{0:0.00}', $okSum)) 'White'
if ($youngCount -gt 0) {
    Say ('   ' + $youngCount + ' 个账号未满 1 小时：HowToFix 的规则，注册满 1 小时后才能领，额度不会丢。') 'Yellow'
}
if ($badCount -gt 0 -or $unkCount -gt 0) {
    Say '   有账号异常：重新双击 add-account.cmd 覆盖它的 token 即可。' 'Yellow'
}
Say '  ==================================================' 'DarkGray'
Say '   每个账号的余额 / 用量：用对应 token 在 howtocode 里输入 /usage 查看' 'DarkGray'

if ($badCount -gt 0 -or $unkCount -gt 0) {
    if ($badCount -gt 0) { Finish 5 } else { Finish 4 }
}
Finish 0
