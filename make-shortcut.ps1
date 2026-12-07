<#
  在桌面创建「一键签到」快捷方式（快捷方式丢了可以再双击 make-shortcut.cmd）
#>
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(936) } catch {}

$Root   = Split-Path -Parent $MyInvocation.MyCommand.Path
$Target = Join-Path $Root 'checkin.cmd'
$Desk   = [Environment]::GetFolderPath('Desktop')
$Lnk    = Join-Path $Desk '一键签到.lnk'

if (-not (Test-Path -LiteralPath $Target)) {
    Write-Host '  × 找不到 checkin.cmd，脚本可能被移动过了。' -ForegroundColor Red
    Read-Host '  按回车键关闭'
    exit 1
}

try {
    $ws = New-Object -ComObject WScript.Shell
    $sc = $ws.CreateShortcut($Lnk)
    $sc.TargetPath       = $Target
    $sc.WorkingDirectory = $Root
    $sc.Description      = 'HowToFix 每日 $5 额度一键领取'
    $sc.WindowStyle      = 1
    $sc.Save()
    Write-Host ''
    Write-Host '  已在桌面创建快捷方式：一键签到' -ForegroundColor Green
    Write-Host ('  指向：' + $Target) -ForegroundColor DarkGray
    Write-Host ''
} catch {
    Write-Host ('  × 创建失败：' + $_.Exception.Message) -ForegroundColor Red
}

Read-Host '  按回车键关闭'
