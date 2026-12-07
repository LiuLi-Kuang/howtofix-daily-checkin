<#
  HowToFix 每日签到助手（howtofix-checkin）
  非官方脚本：只调用官方 CLI howtocode 的 checkin 子命令，不模拟网页、不抓接口。

  依赖：Node.js >= 22.19、howtocode（npm install -g howtocode）
  用法：
    双击 checkin.cmd            领取今日额度（常用）
    双击 status.cmd             只看今天签没签，不领取
    powershell -ExecutionPolicy Bypass -File checkin.ps1 -Help      显示帮助
  参数：
    -StatusOnly   只查询状态
    -NoPause      结束不等待按键（给计划任务/调试用）
    -Help         打印帮助后退出
  退出码：
    0 正常（含"今天已签""账号未满 1 小时"等非错误情况）
    2 Node.js 缺失或版本低于 22.19
    3 howtocode 安装失败
    4 无法识别签到状态
    5 领取失败
#>
param(
    [switch]$StatusOnly,
    [switch]$NoPause,
    [switch]$Help
)

$Script:Version = '1.0.0'
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(936) } catch {}

$Root    = Split-Path -Parent $MyInvocation.MyCommand.Path
$LogDir  = Join-Path $Root 'logs'
if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$LogFile = Join-Path $LogDir ((Get-Date).ToString('yyyy-MM') + '.log')
$Need    = [version]'22.19.0'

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

function Invoke-Checkin {
    param([string]$Exe, [switch]$Status)
    $argv = @('checkin')
    if ($Status) { $argv += '--status' }
    $raw  = (& $Exe @argv 2>&1 | Out-String)
    $code = $LASTEXITCODE
    return [pscustomobject]@{ Code = $code; Out = $raw }
}

function Finish {
    param([int]$Code = 0)
    Say ''
    Say '  --------------------------------------------------' 'DarkGray'
    if (-not $NoPause) { [void](Read-Host '  按回车键关闭窗口') }
    exit $Code
}

if ($Help) {
    Say ''
    Say ('  HowToFix 每日签到助手  v' + $Script:Version) 'White'
    Say '  非官方脚本，只调用官方 CLI howtocode 的 checkin 子命令。' 'DarkGray'
    Say ''
    Say '  用法：' 'Cyan'
    Say '    checkin.cmd                     领取今日额度' 'Gray'
    Say '    status.cmd                      只看今天签没签' 'Gray'
    Say '    powershell -File checkin.ps1 -StatusOnly -NoPause     脚本内调用' 'Gray'
    Say ''
    Say '  退出码：0 正常 / 2 Node 问题 / 3 安装失败 / 4 状态未知 / 5 领取失败' 'Cyan'
    Say ''
    exit 0
}

try { $Host.UI.RawUI.WindowTitle = '一键签到 · HowToFix 每日额度' } catch {}
Head
Write-Log ('==== start | StatusOnly=' + $StatusOnly + ' | NoPause=' + $NoPause + ' ====')

# ---------- 1. Node.js ----------
Say '  [1/3] 检查 Node.js ...' 'Cyan'
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if (-not $nodeCmd) {
    Say '   × 没找到 Node.js，脚本无法继续。' 'Red'
    Say '     请先安装 Node.js 22.19 或更高版本，再双击一次：' 'Yellow'
    Say '     https://nodejs.org/zh-cn' 'Yellow'
    Write-Log 'FAIL: node not found'
    Start-Process 'https://nodejs.org/zh-cn'
    Finish 2
}
$nodeRaw = ''
try { $nodeRaw = (& node --version 2>$null | Out-String).Trim() } catch {}
$nodeVer = $null
try { $nodeVer = [version]($nodeRaw.TrimStart('v', 'V')) } catch {}
if (-not $nodeVer -or $nodeVer -lt $Need) {
    Say ('   × 当前 Node.js 版本：' + $nodeRaw + '，需要 22.19 或更高。') 'Red'
    Say '     请到官网下载 LTS 版覆盖安装：https://nodejs.org/zh-cn' 'Yellow'
    Write-Log ('FAIL: node version ' + $nodeRaw)
    Start-Process 'https://nodejs.org/zh-cn'
    Finish 2
}
Say ('   √ Node.js ' + $nodeRaw) 'Green'

# ---------- 2. howtocode ----------
Say ''
Say '  [2/3] 检查 howtocode ...' 'Cyan'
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
        Say '   × 安装失败。请检查网络或代理后重新双击本脚本。' 'Red'
        Say '     手动安装命令：npm install -g howtocode' 'Yellow'
        Write-Log 'FAIL: howtocode install failed'
        Finish 3
    }
}
$hcVer = ''
try { $hcVer = (& $exe --version 2>$null | Out-String).Trim() } catch {}
Say ('   √ howtocode ' + $hcVer + '  (' + $exe + ')') 'Green'
Write-Log ('howtocode=' + $exe + ' version=' + $hcVer)

# ---------- 3. 签到 ----------
Say ''
Say '  [3/3] 查询今日签到状态 ...' 'Cyan'
$st = Invoke-Checkin -Exe $exe -Status
Write-Log ('status: ' + (Flat $st.Out))

if ($st.Out -match 'needs a signed-in account') {
    Say ''
    Say '   ⚠ 这个 CLI 还没连接账号，首次使用只需设置一次（约 2 分钟）：' 'Yellow'
    Say ''
    Say '     1. 打开 https://howtofix.id 注册 / 登录（支持 Google 账号）' 'Gray'
    Say '     2. 打开 https://howtofix.id/keys 创建 token（sk- 开头），复制' 'Gray'
    Say '     3. 在 howtocode 里粘贴：/connect sk-你的token  然后回车' 'Gray'
    Say ''
    Say '     设置好之后，以后每天双击本脚本就会自动 +$5，不需要再操作。' 'Green'
    Say ''
    if (-not $StatusOnly) {
        $ans = Read-Host '  现在打开「取 key 页面」并启动 howtocode？(Y/n)'
        if ($ans -ne 'n' -and $ans -ne 'N' -and $ans -ne 'no') {
            Start-Process 'https://howtofix.id/keys'
            Start-Process -FilePath 'cmd.exe' -WorkingDirectory $Root -ArgumentList '/k', ('"' + $exe + '"')
            Say ''
            Say '   已打开浏览器取 key 页面，并启动了 howtocode 窗口。' 'Green'
            Say '   在 howtocode 里粘贴 /connect sk-xxx 回车，成功后重新双击本脚本即可。' 'Green'
        }
    }
    Finish 0
}

if ($StatusOnly) {
    if ($st.Out -match 'already claimed today') {
        $today = ''
        if ($st.Out -match 'already claimed today[^\$]*\$([0-9.]+)') { $today = $Matches[1] }
        Say ('   √ 今天已签到' + $(if ($today) { '，今日入账 +$' + $today } else { '' })) 'Green'
    } elseif ($st.Out -match 'not claimed yet today') {
        Say '   ○ 今天还没签到（双击 checkin.cmd 即可领取）' 'Yellow'
    } else {
        Say ('   ? 状态未知，原始输出：' + $st.Out.Trim()) 'Yellow'
    }
    Finish 0
}

if ($st.Out -match 'already claimed today') {
    $today = ''
    if ($st.Out -match 'already claimed today[^\$]*\$([0-9.]+)') { $today = $Matches[1] }
    Say ''
    Say ('   √ 今天已经签过了' + $(if ($today) { '，今日已入账 +$' + $today } else { '' })) 'Green'
    Say '     （服务端按自己的日期算，一天只发一次，明天再双击即可）' 'DarkGray'
    Write-Log 'already claimed today'
    Finish 0
}

if ($st.Out -notmatch 'not claimed yet today') {
    Say ''
    Say '   ? 没能识别签到状态，原始输出：' 'Yellow'
    Say ('     ' + $st.Out.Trim()) 'DarkGray'
    Say '   稍后重试，或到 https://howtofix.id 看看账号状态。' 'Yellow'
    Write-Log ('WARN unknown status: ' + (Flat $st.Out))
    Finish 4
}

Say '   今天还没签，正在领取 ...' 'Yellow'
$ck = Invoke-Checkin -Exe $exe
Write-Log ('claim: ' + (Flat $ck.Out) + ' | code=' + $ck.Code)

if ($ck.Out -match 'claimed[^\$]*\$([0-9.]+)') {
    $amt = $Matches[1]
    Say ''
    Say '  ==================================================' 'Green'
    Say ('    签到成功！今日额度 +$' + $amt + ' 已到账') 'Green'
    Say '  ==================================================' 'Green'
    Say '    累计余额 & 今日用量可在 howtocode 里输入 /usage 查看' 'DarkGray'
    Finish 0
}
if ($ck.Out -match 'already claimed today') {
    Say ''
    Say '   √ 今天已经签过了（可能刚刚在别处领过）。' 'Green'
    Finish 0
}

if ($ck.Out -match 'at least 1 hour old|1 hour old') {
    Say ''
    Say '   ⏳ 账号还不满 1 小时，暂时领不了 —— 这不是出错。' 'Yellow'
    Say '     HowToFix 的规则：账号注册满 1 小时后才能领每日签到额度。' 'Gray'
    Say '     过 1 小时后再双击一次即可，额度不会跑掉。' 'Gray'
    Finish 0
}

Say ''
Say '   × 领取失败，原始输出：' 'Red'
Say ('     ' + $ck.Out.Trim()) 'DarkGray'
Say '   常见原因：账号注册未满 1 小时、token 失效、活动规则调整、网络问题。' 'Yellow'
Say '   若是 token 问题：重新运行 howtocode 后执行 /connect 重新连接。' 'Yellow'
Finish 5
