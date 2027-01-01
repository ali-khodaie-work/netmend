#Requires -Version 5.1
<#
.SYNOPSIS
    Installs Netmend for the current user and creates Desktop / Start Menu shortcuts.

.DESCRIPTION
    Copies src\ and assets\ to %LOCALAPPDATA%\Netmend\app, then creates "Netmend" shortcuts.
    No administrator rights are required and nothing outside the current user profile is touched.

.PARAMETER InstallDir
    Application folder. Default: %LOCALAPPDATA%\Netmend\app

.PARAMETER NoDesktopShortcut
    Skip creating the Desktop shortcut.

.PARAMETER NoStartMenuShortcut
    Skip creating the Start Menu shortcut.

.PARAMETER NoLaunch
    Do not start Netmend after installation.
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
$entrySource = Join-Path $sourceSrc 'Netmend.ps1'

if (-not (Test-Path -LiteralPath $entrySource -PathType Leaf)) {
    throw "فایل‌های برنامه در کنار Install.ps1 پیدا نشد: $entrySource"
}

if ([string]::IsNullOrWhiteSpace($InstallDir)) {
    $InstallDir = Join-Path $env:LOCALAPPDATA 'Netmend\app'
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
$entry = Join-Path $InstallDir 'src\Netmend.ps1'
$icon = Join-Path $InstallDir 'assets\brand\netmend.ico'
$launcherExe = Join-Path $InstallDir 'Netmend.exe'
$launcherSource = Join-Path $InstallDir 'src\NetmendLauncher.cs'
$shortcutArgs = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $entry + '"'

function Build-NetmendLauncher {
    $candidates = @(
        (Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
        (Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe')
    )
    $csc = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not $csc) { throw 'کامپایلر C# دات‌نت پیدا نشد؛ Netmend.exe ساخته نشد.' }
    if (-not (Test-Path -LiteralPath $launcherSource -PathType Leaf)) { throw "سورس اجرایی Netmend پیدا نشد: $launcherSource" }
    $tmpExe = $launcherExe + '.tmp'
    if (Test-Path -LiteralPath $tmpExe) { Remove-Item -LiteralPath $tmpExe -Force }
    $cscOut = & $csc /nologo /target:winexe /optimize+ /codepage:65001 ('/win32icon:' + $icon) /r:System.Windows.Forms.dll ('/out:' + $tmpExe) $launcherSource 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tmpExe -PathType Leaf)) {
        throw ("ساخت Netmend.exe ناموفق بود: " + (($cscOut | Out-String).Trim()))
    }
    if (Test-Path -LiteralPath $launcherExe) { Remove-Item -LiteralPath $launcherExe -Force }
    [IO.File]::Move($tmpExe, $launcherExe)
}

function New-NetmendShortcut {
    param([string]$LnkPath)
    $dir = Split-Path -Parent $LnkPath
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $ws = New-Object -ComObject WScript.Shell
    # WScript.Shell cannot save directly to a Unicode filename, so save under an ASCII temp name
    # in the same folder and rename it with .NET (which fully supports Unicode paths).
    $tmp = Join-Path $dir ('netmend-tmp-' + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.lnk')
    try {
        $sc = $ws.CreateShortcut($tmp)
        $sc.TargetPath = $launcherExe
        $sc.Arguments = ''
        $sc.WorkingDirectory = $InstallDir
        $sc.IconLocation = $launcherExe + ',0'
        $sc.Description = 'Netmend — تشخیص و تعمیر خودکار اختلال‌های اینترنت ناشی از پروکسی و VPNهای جامانده'
        $sc.WindowStyle = 1
        $sc.Save()
        if (Test-Path -LiteralPath $LnkPath) { Remove-Item -LiteralPath $LnkPath -Force }
        [IO.File]::Move($tmp, $LnkPath)
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
}

Write-Output 'در حال نصب Netmend...'

if ($installFull -ieq $repoFull) {
    Write-Output 'برنامه از همین پوشه اجرا می‌شود؛ کپی فایل‌ها لازم نیست.'
} else {
    if (-not (Test-Path -LiteralPath $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }
    Copy-AppTree -From $sourceSrc -To (Join-Path $InstallDir 'src')
    Copy-AppTree -From $sourceAssets -To (Join-Path $InstallDir 'assets')
    Write-Output ("فایل‌های برنامه کپی شد: " + $InstallDir)
}

if (-not (Test-Path -LiteralPath $entry -PathType Leaf)) { throw "نصب کامل نشد؛ فایل اجرایی پیدا نشد: $entry" }
Build-NetmendLauncher
if (-not (Test-Path -LiteralPath $launcherExe -PathType Leaf)) { throw "نصب کامل نشد؛ فایل اجرایی پیدا نشد: $launcherExe" }

$made = @()
if (-not $NoDesktopShortcut) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    if ($desktop) {
        $lnk = Join-Path $desktop 'Netmend.lnk'
        New-NetmendShortcut -LnkPath $lnk
        $made += $lnk
    }
}
if (-not $NoStartMenuShortcut) {
    $programs = [Environment]::GetFolderPath('Programs')
    if ($programs) {
        $lnk = Join-Path $programs 'Netmend.lnk'
        New-NetmendShortcut -LnkPath $lnk
        $made += $lnk
    }
}
foreach ($m in $made) { Write-Output ("میان‌بر ساخته شد: " + $m) }

$dataRoot = if ([string]::IsNullOrWhiteSpace($env:NETMEND_HOME)) { Join-Path $env:LOCALAPPDATA 'Netmend' } else { $env:NETMEND_HOME }
Write-Output ("پوشهٔ گزارش‌ها و نسخه‌های پشتیبان: " + $dataRoot)
Write-Output 'نصب کامل شد. برای اجرا، میان‌بر Netmend را باز کنید.'

if (-not $NoLaunch) {
    try {
        Start-Process -FilePath $launcherExe -WorkingDirectory $InstallDir | Out-Null
        Write-Output 'Netmend اجرا شد.'
    } catch {
        Write-Output ("اجرای خودکار ناموفق بود؛ میان‌بر Netmend را دستی باز کنید: " + $_.Exception.Message)
    }
}
