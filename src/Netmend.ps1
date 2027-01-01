param(
    [switch]$AdminTask,
    [string]$RequestFile = '',
    [string]$ResultFile = '',
    [string]$LogFile = '',
    [switch]$NoGui,
    [switch]$DryRun,
    [switch]$NoAuto,
    [switch]$Version
)

$ErrorActionPreference = 'Continue'
$script:AppName = 'Netmend'
$script:AppVersion = '2.2.0'
$script:NoGui = [bool]$NoGui
$script:DryRun = [bool]$DryRun
$script:NoAutoRun = [bool]$NoAuto

if ($Version) {
    [Console]::Out.WriteLine("$($script:AppName) $($script:AppVersion)")
    exit 0
}

# Data root holds logs and backups. It can be redirected for development/tests.
if ([string]::IsNullOrWhiteSpace($env:NETMEND_HOME)) {
    $script:AppRoot = Join-Path $env:LOCALAPPDATA 'Netmend'
} else {
    $script:AppRoot = $env:NETMEND_HOME
}
$script:EntryScript = $PSCommandPath
$script:BackupDir = Join-Path $script:AppRoot 'backups'
$script:LogDir = Join-Path $script:AppRoot 'logs'

# Assets live next to the src folder (both in the repository and in the installed copy).
$parentDir = Split-Path -Parent $PSScriptRoot
$assetCandidate = Join-Path $parentDir 'assets'
if (Test-Path -LiteralPath $assetCandidate -PathType Container) {
    $script:AssetsDir = $assetCandidate
} else {
    $script:AssetsDir = Join-Path $PSScriptRoot 'assets'
}

foreach ($d in @($script:AppRoot, $script:BackupDir, $script:LogDir)) {
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}
if ($LogFile) {
    $script:LogFile = $LogFile
    $logParent = Split-Path -Parent $LogFile
    if ($logParent -and -not (Test-Path -LiteralPath $logParent)) { New-Item -ItemType Directory -Path $logParent -Force | Out-Null }
} else {
    $script:LogFile = Join-Path $script:LogDir ('run-{0}.log' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
}

$script:BackupDone = $false
$script:Busy = $false
$script:LastSummary = $null
$script:UiBuffer = New-Object System.Collections.ArrayList
$script:ListenerPortsCache = $null
$script:ListenerPortsTime = [DateTime]::MinValue

. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'Diagnostics.ps1')
. (Join-Path $PSScriptRoot 'Cleanup.ps1')
. (Join-Path $PSScriptRoot 'Repair.ps1')
. (Join-Path $PSScriptRoot 'Admin.ps1')
. (Join-Path $PSScriptRoot 'OpenCode.ps1')

if ($AdminTask) {
    $script:NoGui = $true
    $script:DryRun = $false
    if (-not $RequestFile -or -not $ResultFile -or -not (Test-Path -LiteralPath $RequestFile)) {
        try { [Console]::Error.WriteLine('Admin batch request file is missing.') } catch { }
        exit 2
    }
    try {
        Invoke-AdminTaskBatch -RequestFile $RequestFile -ResultFile $ResultFile -LogFile $LogFile
        exit 0
    } catch {
        try { Write-Log ("Admin batch wrapper exception: " + $_.Exception.Message) 'WARN' } catch { }
        exit 2
    }
}

. (Join-Path $PSScriptRoot 'Ui.ps1')
. (Join-Path $PSScriptRoot 'Workflow.ps1')

if ($NoGui) {
    $summary = Invoke-RepairWorkflow
    try {
        $proxyState = 'clean'
        $proxyChanged = $false
        $proxyFindings = $false
        try { $proxyChanged = [bool]$summary.ProxyCleanupChanged; $proxyFindings = [bool]$summary.ProxyCleanupFindings } catch { }
        if ($proxyChanged) { $proxyState = 'fixed' } elseif ($proxyFindings) { $proxyState = 'needs-fix' }
        [Console]::Out.WriteLine(("SUMMARY exit={0} systemOk={1} dnsOk={2} directOk={3} changedUser={4} adminFix={5} remaining={6} opencode={7} proxyCleanup={8}" -f $summary.ExitCode, $summary.SystemOk, $summary.DnsOk, $summary.DirectOk, $summary.ChangedUser, $summary.AdminFix, (@($summary.RemainingTasks) -join ','), $summary.OpenCodeStatus, $proxyState))
    } catch { }
    exit ([int]$summary.ExitCode)
}

try {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    Show-MainWindow
    exit 0
} catch {
    try { Write-Log ("FATAL GUI exception: " + $_.Exception.Message) 'WARN' } catch { }
    try {
        [System.Windows.Forms.MessageBox]::Show(
            ("خطا در اجرای Netmend:`r`n" + $_.Exception.Message + "`r`n`r`nگزارش‌ها: " + $script:LogDir),
            'Netmend',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button1,
            [System.Windows.Forms.MessageBoxOptions]::RtlReading -bor [System.Windows.Forms.MessageBoxOptions]::RightAlign
        ) | Out-Null
    } catch { }
    exit 2
}
