<#
  HowToFix 每日签到助手 · 安装脚本
  作用：把脚本复制到本机一个固定目录，并在桌面创建「一键签到」快捷方式。

  用法（在仓库目录里执行）：
    powershell -ExecutionPolicy Bypass -File install.ps1
    powershell -ExecutionPolicy Bypass -File install.ps1 -Target "I:\一键签到"
    powershell -ExecutionPolicy Bypass -File install.ps1 -NoShortcut
#>
param(
    [string]$Target = '',
    [switch]$NoShortcut,
    [switch]$NoPause
)

$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(936) } catch {}

$Source = $PSScriptRoot
if (-not $Target) { $Target = Join-Path $env:USERPROFILE 'howtofix-checkin' }

function Say {
    param([string]$Text = '', [string]$Color = 'Gray')
    if ($Text -eq '') { Write-Host ' ' -ForegroundColor $Color } else { Write-Host $Text -ForegroundColor $Color }
}

Say ''
Say '  ==================================================' 'DarkGray'
Say '    HowToFix 每日签到助手 · 安装' 'White'
Say '  ==================================================' 'DarkGray'
Say ''
Say ('  源目录：' + $Source) 'DarkGray'
Say ('  安装到：' + $Target) 'DarkGray'
Say ''

# 1. 准备目录
try {
    if (-not (Test-Path -LiteralPath $Target)) {
        New-Item -ItemType Directory -Path $Target -Force | Out-Null
        Say '   √ 已创建安装目录' 'Green'
    } else {
        Say '   √ 安装目录已存在，覆盖脚本' 'Green'
    }
} catch {
    Say ('   × 无法创建目录：' + $_.Exception.Message) 'Red'
    if (-not $NoPause) { [void](Read-Host '  按回车键关闭窗口') }
    exit 1
}

# 2. 复制文件
$files = @('checkin.ps1', 'checkin.cmd', 'status.cmd', 'add-account.cmd', 'make-shortcut.ps1', 'make-shortcut.cmd')
$sameDir = ($Source.TrimEnd('\') -ieq $Target.TrimEnd('\'))
$copied = 0
foreach ($f in $files) {
    $src = Join-Path $Source $f
    if (-not (Test-Path -LiteralPath $src)) {
        Say ('   ! 缺少文件：' + $f) 'Yellow'
        continue
    }
    if ($sameDir) { $copied++; continue }
    try {
        Copy-Item -LiteralPath $src -Destination (Join-Path $Target $f) -Force -ErrorAction Stop
        $copied++
    } catch {
        Say ('   × 复制失败：' + $f + ' — ' + $_.Exception.Message) 'Red'
    }
}
Say ('   √ 已就位 ' + $copied + ' 个脚本文件') 'Green'

# 2.5 账号目录（每个账号一个子目录，存各自的 token）
$accDir = Join-Path $Target 'accounts'
if (-not (Test-Path -LiteralPath $accDir)) {
    New-Item -ItemType Directory -Path $accDir -Force | Out-Null
    Say '   √ 已创建 accounts 目录（每个账号一个子目录）' 'Green'
} else {
    Say '   √ accounts 目录已存在，保留原有账号' 'Green'
}

# 3. 桌面快捷方式
if ($NoShortcut) {
    Say '   - 已跳过桌面快捷方式（-NoShortcut）' 'DarkGray'
} else {
    try {
        $ps     = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $script = Join-Path $Target 'checkin.ps1'
        $lnk    = Join-Path ([Environment]::GetFolderPath('Desktop')) '一键签到.lnk'
        $ws = New-Object -ComObject WScript.Shell
        $sc = $ws.CreateShortcut($lnk)
        $sc.TargetPath       = $ps
        $sc.Arguments        = '-NoProfile -ExecutionPolicy Bypass -File "' + $script + '"'
        $sc.WorkingDirectory = $Target
        $sc.Description      = 'HowToFix 每日 $5 额度一键领取'
        $sc.WindowStyle      = 1
        $sc.Save()
        Say ('   √ 桌面快捷方式：' + $lnk) 'Green'
    } catch {
        Say ('   ! 快捷方式创建失败：' + $_.Exception.Message) 'Yellow'
        Say '     可以直接双击安装目录里的 checkin.cmd' 'DarkGray'
    }
}

Say ''
Say '  下一步：' 'Cyan'
Say '    1. 双击桌面「一键签到」→ 它会检查 Node / howtocode' 'Gray'
Say '    2. 还没有账号时会提示添加：用该账号登录 howtofix.id，在 /keys 建 token 粘贴进去' 'Gray'
Say '    3. 有几个账号就加几次（也可双击 add-account.cmd），之后每天双击一次全部领完' 'Gray'
Say '    4. 新账号需注册满 1 小时才能领第一次' 'Gray'
Say ''
if (-not $NoPause) { [void](Read-Host '  按回车键关闭窗口') }
exit 0
