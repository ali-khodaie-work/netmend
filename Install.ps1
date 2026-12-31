#Requires -Version 5.1
<#
.SYNOPSIS
    Installs NetMind for the current user and creates Desktop / Start Menu shortcuts.

.DESCRIPTION
    Copies src\ and assets\ to %LOCALAPPDATA%\NetMind\app, then creates "NetMind" shortcuts.
    No administrator rights are required and nothing outside the current user profile is touched.

.PARAMETER InstallDir
    Application folder. Default: %LOCALAPPDATA%\NetMind\app

.PARAMETER NoDesktopShortcut
    Skip creating the Desktop shortcut.

.PARAMETER NoStartMenuShortcut
    Skip creating the Start Menu shortcut.

.PARAMETER NoLaunch
    Do not start NetMind after installation.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = '',
    [switch]$NoDesktopShortcut,
    [switch]$NoStartMenuShortcut,
    [switch]$NoLaunch
)

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
$sourceSrc = Join-Path $repoRoot 'src'
$sourceAssets = Join-Path $repoRoot 'assets'
$entrySource = Join-Path $sourceSrc 'NetMind.ps1'

if (-not (Test-Path -LiteralPath $entrySource -PathType Leaf)) {
    throw "فایل‌های برنامه در کنار Install.ps1 پیدا نشد: $entrySource"
}

if ([string]::IsNullOrWhiteSpace($InstallDir)) {
    $InstallDir = Join-Path $env:LOCALAPPDATA 'NetMind\app'
}
$InstallDir = [IO.Path]::GetFullPath($InstallDir)
$repoFull = [IO.Path]::GetFullPath($repoRoot).TrimEnd('\')
$installFull = $InstallDir.TrimEnd('\')

function Copy-AppTree {
    param([string]$From, [string]$To)
    if (-not (Test-Path -LiteralPath $To)) { New-Item -ItemType Directory -Path $To -Force | Out-Null }
    $fromFull = [IO.Path]::GetFullPath($From)
    foreach ($item in @(Get-ChildItem -LiteralPath $fromFull -Recurse -File)) {
        $rel = $item.FullName.Substring($fromFull.Length).TrimStart('\')
        $dest = Join-Path $To $rel
        $destDir = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $destDir)) { New-Item -ItemType Directory -Path $destDir -Force | Out-Null }
        Copy-Item -LiteralPath $item.FullName -Destination $dest -Force
    }
}

$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$entry = Join-Path $InstallDir 'src\NetMind.ps1'
$icon = Join-Path $InstallDir 'assets\brand\netmind.ico'
$shortcutArgs = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $entry + '"'

function New-NetMindShortcut {
    param([string]$LnkPath)
    $dir = Split-Path -Parent $LnkPath
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $ws = New-Object -ComObject WScript.Shell
    # WScript.Shell cannot save directly to a Unicode filename, so save under an ASCII temp name
    # in the same folder and rename it with .NET (which fully supports Unicode paths).
    $tmp = Join-Path $dir ('netmind-tmp-' + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.lnk')
    try {
        $sc = $ws.CreateShortcut($tmp)
        $sc.TargetPath = $psExe
        $sc.Arguments = $shortcutArgs
        $sc.WorkingDirectory = $InstallDir
        $sc.IconLocation = $icon + ',0'
        $sc.Description = 'NetMind — تشخیص و تعمیر خودکار اختلال‌های اینترنت ناشی از پروکسی و VPNهای جامانده'
        $sc.WindowStyle = 1
        $sc.Save()
        if (Test-Path -LiteralPath $LnkPath) { Remove-Item -LiteralPath $LnkPath -Force }
        [IO.File]::Move($tmp, $LnkPath)
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
}

Write-Output 'در حال نصب NetMind...'

if ($installFull -ieq $repoFull) {
    Write-Output 'برنامه از همین پوشه اجرا می‌شود؛ کپی فایل‌ها لازم نیست.'
} else {
    if (-not (Test-Path -LiteralPath $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }
    Copy-AppTree -From $sourceSrc -To (Join-Path $InstallDir 'src')
    Copy-AppTree -From $sourceAssets -To (Join-Path $InstallDir 'assets')
    Write-Output ("فایل‌های برنامه کپی شد: " + $InstallDir)
}

if (-not (Test-Path -LiteralPath $entry -PathType Leaf)) { throw "نصب کامل نشد؛ فایل اجرایی پیدا نشد: $entry" }

$made = @()
if (-not $NoDesktopShortcut) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    if ($desktop) {
        $lnk = Join-Path $desktop 'NetMind.lnk'
        New-NetMindShortcut -LnkPath $lnk
        $made += $lnk
    }
}
if (-not $NoStartMenuShortcut) {
    $programs = [Environment]::GetFolderPath('Programs')
    if ($programs) {
        $lnk = Join-Path $programs 'NetMind.lnk'
        New-NetMindShortcut -LnkPath $lnk
        $made += $lnk
    }
}
foreach ($m in $made) { Write-Output ("میان‌بر ساخته شد: " + $m) }

$dataRoot = if ([string]::IsNullOrWhiteSpace($env:NETMIND_HOME)) { Join-Path $env:LOCALAPPDATA 'NetMind' } else { $env:NETMIND_HOME }
Write-Output ("پوشهٔ گزارش‌ها و نسخه‌های پشتیبان: " + $dataRoot)
Write-Output 'نصب کامل شد. برای اجرا، میان‌بر NetMind را باز کنید.'

if (-not $NoLaunch) {
    try {
        Start-Process -FilePath $psExe -ArgumentList $shortcutArgs -WorkingDirectory $InstallDir | Out-Null
        Write-Output 'NetMind اجرا شد.'
    } catch {
        Write-Output ("اجرای خودکار ناموفق بود؛ میان‌بر NetMind را دستی باز کنید: " + $_.Exception.Message)
    }
}
