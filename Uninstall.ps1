#Requires -Version 5.1
<#
.SYNOPSIS
    Removes the NetMind shortcuts and installed program files for the current user.

.DESCRIPTION
    Logs and backup files in %LOCALAPPDATA%\NetMind (logs, backups) are kept unless -PurgeData is given.

.PARAMETER InstallDir
    Application folder. Default: %LOCALAPPDATA%\NetMind\app

.PARAMETER PurgeData
    Also delete the logs and backups folders.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = '',
    [switch]$PurgeData
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($InstallDir)) {
    $InstallDir = Join-Path $env:LOCALAPPDATA 'NetMind\app'
}
$InstallDir = [IO.Path]::GetFullPath($InstallDir)

$removed = @()
foreach ($name in @('Desktop', 'Programs')) {
    $folder = [Environment]::GetFolderPath($name)
    if (-not $folder) { continue }
    $lnk = Join-Path $folder 'NetMind.lnk'
    if (Test-Path -LiteralPath $lnk) {
        Remove-Item -LiteralPath $lnk -Force
        $removed += $lnk
    }
}

if (Test-Path -LiteralPath $InstallDir) {
    try {
        Remove-Item -LiteralPath $InstallDir -Recurse -Force
        $removed += $InstallDir
    } catch {
        Write-Output ("حذف پوشهٔ برنامه ناموفق بود؛ اگر NetMind باز است آن را ببندید و دوباره تلاش کنید: " + $_.Exception.Message)
    }
}

$dataRoot = if ([string]::IsNullOrWhiteSpace($env:NETMIND_HOME)) { Join-Path $env:LOCALAPPDATA 'NetMind' } else { $env:NETMIND_HOME }
if ($PurgeData) {
    foreach ($sub in @('logs', 'backups')) {
        $p = Join-Path $dataRoot $sub
        if (Test-Path -LiteralPath $p) {
            Remove-Item -LiteralPath $p -Recurse -Force
            $removed += $p
        }
    }
}

if ($removed.Count -eq 0) {
    Write-Output 'موردی برای حذف پیدا نشد؛ NetMind نصب نشده بود.'
} else {
    foreach ($r in $removed) { Write-Output ("حذف شد: " + $r) }
}
if ($PurgeData) {
    Write-Output 'گزارش‌ها و نسخه‌های پشتیبان هم پاک شدند.'
} else {
    Write-Output ("گزارش‌ها و نسخه‌های پشتیبان نگه داشته شدند: " + $dataRoot)
}
