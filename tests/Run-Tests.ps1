#Requires -Version 5.1
<#
.SYNOPSIS
    Dependency-free test runner for Netmend (works with Windows PowerShell 5.1 and PowerShell 7).

.DESCRIPTION
    Runs static checks, unit tests for pure helper functions, a UI control compile check,
    and an end-to-end dry-run of the workflow in an isolated temporary data folder.
    Exit code 0 means every test passed.

.PARAMETER SkipIntegration
    Skip the end-to-end -NoGui -DryRun run (which touches the network for connectivity tests).
#>
[CmdletBinding()]
param(
    [switch]$SkipIntegration
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$srcDir = Join-Path $repoRoot 'src'
$assetsDir = Join-Path $repoRoot 'assets'

$script:Passed = 0
$script:Failed = 0
$script:Failures = New-Object System.Collections.Generic.List[string]

function Write-Section {
    param([string]$Name)
    Write-Host ''
    Write-Host ("== " + $Name + " ==") -ForegroundColor Cyan
}

function Add-Result {
    param([bool]$Ok, [string]$Name, [string]$Detail = '')
    if ($Ok) {
        $script:Passed++
        Write-Host ("  [PASS] " + $Name)
    } else {
        $script:Failed++
        $msg = if ($Detail) { $Name + ' — ' + $Detail } else { $Name }
        $script:Failures.Add($msg)
        Write-Host ("  [FAIL] " + $msg) -ForegroundColor Red
    }
}

function Assert-True {
    param([bool]$Condition, [string]$Name, [string]$Detail = '')
    Add-Result -Ok $Condition -Name $Name -Detail $Detail
}

function Assert-Equal {
    param($Expected, $Actual, [string]$Name)
    $ok = ($Expected -eq $Actual)
    $detail = ''
    if (-not $ok) { $detail = "expected [$Expected], got [$Actual]" }
    Add-Result -Ok $ok -Name $Name -Detail $detail
}

function Read-SharedText {
    # Reads a redirected output file even if a short-lived child process still holds its handle.
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return '' }
    $fs = $null; $sr = $null
    try {
        $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $sr = New-Object System.IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)
        return $sr.ReadToEnd()
    } catch {
        return ''
    } finally {
        if ($sr) { $sr.Dispose() }
        if ($fs) { $fs.Dispose() }
    }
}

function New-TestConnectionBlob {
    param(
        [uint32]$Version = 46,
        [uint32]$Counter = 3,
        [uint32]$Flags = 3,
        [string]$Proxy = '',
        [string]$Bypass = '',
        [string]$Pac = '',
        [byte[]]$Trailing = $null
    )
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    try {
        $pb = [Text.Encoding]::ASCII.GetBytes($Proxy)
        $bb = [Text.Encoding]::ASCII.GetBytes($Bypass)
        $ab = [Text.Encoding]::ASCII.GetBytes($Pac)
        $bw.Write([uint32]$Version)
        $bw.Write([uint32]$Counter)
        $bw.Write([uint32]$Flags)
        $bw.Write([uint32]$pb.Length)
        if ($pb.Length -gt 0) { $bw.Write($pb) }
        $bw.Write([uint32]$bb.Length)
        if ($bb.Length -gt 0) { $bw.Write($bb) }
        $bw.Write([uint32]$ab.Length)
        if ($ab.Length -gt 0) { $bw.Write($ab) }
        if ($Trailing -and $Trailing.Length -gt 0) { $bw.Write([byte[]]$Trailing) }
        $bw.Flush()
        return ,([byte[]]$ms.ToArray())
    } finally {
        $bw.Close(); $ms.Close()
    }
}

# ---------------------------------------------------------------------------
Write-Section 'Repository layout'

$requiredFiles = @(
    'README.md',
    'LICENSE',
    'SECURITY.md',
    'CONTRIBUTING.md',
    '.gitignore',
    'Install.ps1',
    'Uninstall.ps1',
    'Netmend.cmd',
    'Install.cmd',
    'Uninstall.cmd',
    'src\Netmend.ps1',
    'src\Common.ps1',
    'src\Diagnostics.ps1',
    'src\Repair.ps1',
    'src\Admin.ps1',
    'src\OpenCode.ps1',
    'src\OpenCodeJson.cs',
    'src\Workflow.ps1',
    'src\Ui.ps1',
    'src\UiControls.cs',
    'assets\brand\logo.svg',
    'assets\brand\netmend.ico',
    'assets\brand\netmend-256.png',
    'assets\brand\netmend-512.png',
    'assets\fonts\Vazirmatn-Regular.ttf',
    'assets\fonts\Vazirmatn-Medium.ttf',
    'assets\fonts\Vazirmatn-SemiBold.ttf',
    'assets\fonts\Vazirmatn-Bold.ttf',
    'assets\fonts\OFL.txt'
)
foreach ($rel in $requiredFiles) {
    $p = Join-Path $repoRoot $rel
    Assert-True -Condition (Test-Path -LiteralPath $p -PathType Leaf) -Name ("exists: " + $rel)
}

# ---------------------------------------------------------------------------
Write-Section 'PowerShell syntax and UTF-8 BOM'

$psFiles = @(Get-ChildItem -LiteralPath $repoRoot -Recurse -File -Filter '*.ps1' | Where-Object { $_.FullName -notmatch '\\\.git\\' })
Assert-True -Condition ($psFiles.Count -ge 8) -Name ("found PowerShell files (" + $psFiles.Count + ")")
foreach ($f in $psFiles) {
    $rel = $f.FullName.Substring($repoRoot.Length).TrimStart('\')
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$errors)
    $errCount = 0
    if ($errors) { $errCount = @($errors).Count }
    Assert-True -Condition ($errCount -eq 0) -Name ("syntax: " + $rel) -Detail (($errors | Select-Object -First 1 | ForEach-Object { $_.Message }) -join '; ')

    $bytes = [IO.File]::ReadAllBytes($f.FullName)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    Assert-True -Condition $hasBom -Name ("UTF-8 BOM: " + $rel)
}

# Every .ps1 must decode cleanly as UTF-8 (strict) and contain no replacement characters.
$strictUtf8 = New-Object System.Text.UTF8Encoding($false, $true)
foreach ($f in $psFiles) {
    $rel = $f.FullName.Substring($repoRoot.Length).TrimStart('\')
    $ok = $true
    try { [void]$strictUtf8.GetString([IO.File]::ReadAllBytes($f.FullName)) } catch { $ok = $false }
    Assert-True -Condition $ok -Name ("valid UTF-8: " + $rel)
}

# ---------------------------------------------------------------------------
Write-Section 'Brand assets'

try {
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    $iconPath = Join-Path $assetsDir 'brand\netmend.ico'
    $icon = New-Object System.Drawing.Icon($iconPath)
    Assert-True -Condition ($icon.Width -ge 16 -and $icon.Height -ge 16) -Name ("icon loads (" + $icon.Width + "x" + $icon.Height + ")")
    $icon.Dispose()
    $png = [System.Drawing.Image]::FromFile((Join-Path $assetsDir 'brand\netmend-256.png'))
    Assert-True -Condition ($png.Width -eq 256 -and $png.Height -eq 256) -Name 'brand PNG is 256x256'
    $png.Dispose()
    foreach ($fontName in @('Vazirmatn-Regular.ttf', 'Vazirmatn-Bold.ttf')) {
        $fc = New-Object System.Drawing.Text.PrivateFontCollection
        $fc.AddFontFile((Join-Path $assetsDir ('fonts\' + $fontName)))
        Assert-True -Condition ($fc.Families.Count -ge 1) -Name ("font loads: " + $fontName)
        $fc.Dispose()
    }
} catch {
    Assert-True -Condition $false -Name 'brand assets load' -Detail $_.Exception.Message
}

# ---------------------------------------------------------------------------
Write-Section 'UI controls compile (C# 5 / .NET Framework)'

try {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    if ($PSVersionTable.PSEdition -eq 'Core') {
        # PowerShell 7 (.NET): the default reference set omits WinForms/Drawing, so pass the .NET
        # reference assemblies plus the WinForms and Drawing assemblies that PowerShell 7 ships with.
        $uiRefs = New-Object System.Collections.Generic.List[string]
        $refDir = Join-Path (Split-Path -Parent ([psobject].Assembly.Location)) 'ref'
        if (Test-Path -LiteralPath $refDir) {
            foreach ($dll in @(Get-ChildItem -LiteralPath $refDir -Filter '*.dll' -File)) { $uiRefs.Add($dll.FullName) }
        }
        foreach ($p in @([System.Windows.Forms.Form].Assembly.Location, [System.Drawing.Graphics].Assembly.Location)) {
            if ($p -and -not $uiRefs.Contains($p)) { $uiRefs.Add($p) }
        }
        $uiRefs = $uiRefs.ToArray()
    } else {
        $uiRefs = @('System.dll', 'System.Core.dll', 'System.Drawing.dll', 'System.Windows.Forms.dll')
    }
    $uiCompileError = ''
    try {
        Add-Type -Path (Join-Path $srcDir 'UiControls.cs') -ReferencedAssemblies $uiRefs -ErrorAction Stop
    } catch {
        $uiCompileError = $_.Exception.Message
    }
    if ([bool]('NetmendUI.Palette' -as [type])) {
        Assert-True -Condition $true -Name 'UiControls.cs compiles and exposes NetmendUI.Palette'
        Assert-True -Condition ([bool]('NetmendUI.LogView' -as [type])) -Name 'NetmendUI.LogView exists'
        Assert-True -Condition ([NetmendUI.Palette]::Accent.R -eq 91 -and [NetmendUI.Palette]::Accent.G -eq 157 -and [NetmendUI.Palette]::Accent.B -eq 255) -Name 'accent colour is #5B9DFF'
    } elseif ($PSVersionTable.PSEdition -eq 'Core' -and $uiCompileError -match 'CS1701|CS0012') {
        # Some PowerShell 7 installs ship a WinForms assembly whose System.Drawing.Common /
        # System.Private.Windows.Core references do not match the assemblies next to it.
        # The Windows PowerShell 5.1 job (the runtime Netmend targets) enforces this compile check.
        $firstLine = ($uiCompileError -split "`r?`n")[0]
        Write-Host ("  [SKIP] UiControls.cs compile under PowerShell 7 (bundled WinForms/Drawing version mismatch): " + $firstLine)
    } else {
        Assert-True -Condition $false -Name 'UiControls.cs compiles' -Detail $uiCompileError
    }
} catch {
    Assert-True -Condition $false -Name 'UI compile check setup (Windows Forms / Drawing assemblies load)' -Detail $_.Exception.Message
}

# ---------------------------------------------------------------------------
Write-Section 'Pure helper functions (src\Common.ps1, src\Diagnostics.ps1)'

$script:NoGui = $true
$script:DryRun = $true
$script:AppRoot = Join-Path $env:TEMP ('netmend-tests-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$script:LogDir = Join-Path $script:AppRoot 'logs'
$script:BackupDir = Join-Path $script:AppRoot 'backups'
$script:LogFile = Join-Path $script:LogDir 'tests.log'
$script:BackupDone = $false
$script:UiBuffer = New-Object System.Collections.ArrayList
$script:ListenerPortsCache = $null
$script:ListenerPortsTime = [DateTime]::MinValue
New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
. (Join-Path $srcDir 'Common.ps1')
. (Join-Path $srcDir 'Diagnostics.ps1')

# Test-LoopbackHost
$loopCases = @(
    @{ Host = 'localhost'; Expected = $true },
    @{ Host = 'LOCALHOST'; Expected = $true },
    @{ Host = '127.0.0.1'; Expected = $true },
    @{ Host = '127.0.0.5'; Expected = $true },
    @{ Host = '::1'; Expected = $true },
    @{ Host = '[::1]'; Expected = $true },
    @{ Host = ' 127.0.0.1 '; Expected = $true },
    @{ Host = '192.168.1.10'; Expected = $false },
    @{ Host = 'example.com'; Expected = $false },
    @{ Host = ''; Expected = $false }
)
foreach ($c in $loopCases) {
    Assert-Equal -Expected $c.Expected -Actual (Test-LoopbackHost $c.Host) -Name ("Test-LoopbackHost '" + $c.Host + "'")
}

# Get-ProxyEndpoints
$ep = @(Get-ProxyEndpoints -ProxyString '127.0.0.1:10809')
Assert-Equal -Expected 1 -Actual $ep.Count -Name 'single proxy endpoint parsed'
Assert-Equal -Expected '127.0.0.1' -Actual $ep[0].Host -Name 'proxy host parsed'
Assert-Equal -Expected 10809 -Actual $ep[0].Port -Name 'proxy port parsed'
Assert-Equal -Expected $true -Actual $ep[0].IsLoopback -Name 'loopback endpoint detected'

$ep = @(Get-ProxyEndpoints -ProxyString 'http=127.0.0.1:8080;https=127.0.0.1:8443')
Assert-Equal -Expected 2 -Actual $ep.Count -Name 'scheme-qualified endpoints parsed'
Assert-Equal -Expected 'http' -Actual $ep[0].Scheme -Name 'first scheme parsed'
Assert-Equal -Expected 8080 -Actual $ep[0].Port -Name 'first scheme port parsed'
Assert-Equal -Expected 'https' -Actual $ep[1].Scheme -Name 'second scheme parsed'
Assert-Equal -Expected 8443 -Actual $ep[1].Port -Name 'second scheme port parsed'

$ep = @(Get-ProxyEndpoints -ProxyString 'socks=localhost:1080')
Assert-Equal -Expected $true -Actual $ep[0].IsLoopback -Name 'socks=localhost is loopback'
Assert-Equal -Expected 1080 -Actual $ep[0].Port -Name 'socks port parsed'

$ep = @(Get-ProxyEndpoints -ProxyString 'http=proxy.example')
Assert-Equal -Expected 80 -Actual $ep[0].Port -Name 'http default port is 80'
Assert-Equal -Expected $false -Actual $ep[0].IsLoopback -Name 'remote proxy is not loopback'

$ep = @(Get-ProxyEndpoints -ProxyString 'https=proxy.example')
Assert-Equal -Expected 443 -Actual $ep[0].Port -Name 'https default port is 443'

$ep = @(Get-ProxyEndpoints -ProxyString '[::1]:7890')
Assert-Equal -Expected '::1' -Actual $ep[0].Host -Name 'bracketed IPv6 host parsed'
Assert-Equal -Expected 7890 -Actual $ep[0].Port -Name 'bracketed IPv6 port parsed'
Assert-Equal -Expected $true -Actual $ep[0].IsLoopback -Name 'bracketed IPv6 loopback detected'

$ep = @(Get-ProxyEndpoints -ProxyString 'http://127.0.0.1:8888/path')
Assert-Equal -Expected 1 -Actual $ep.Count -Name 'URL-style endpoint parsed'
Assert-Equal -Expected 8888 -Actual $ep[0].Port -Name 'URL-style port parsed'

$ep = @(Get-ProxyEndpoints -ProxyString '   ;  ')
Assert-Equal -Expected 0 -Actual $ep.Count -Name 'blank proxy string yields no endpoints'

# Connection blobs
$trail = [byte[]](1, 2, 3, 4)
$raw = New-TestConnectionBlob -Flags 3 -Proxy '127.0.0.1:10809' -Bypass 'localhost;127.*' -Pac 'http://127.0.0.1:1080/pac' -Trailing $trail
$parsed = ConvertFrom-ConnectionBlob -Bytes $raw
Assert-True -Condition ($null -ne $parsed) -Name 'connection blob parses'
Assert-Equal -Expected 46 -Actual $parsed.Version -Name 'blob version preserved'
Assert-Equal -Expected 3 -Actual $parsed.Counter -Name 'blob counter preserved'
Assert-Equal -Expected 3 -Actual $parsed.Flags -Name 'blob flags parsed'
Assert-Equal -Expected '127.0.0.1:10809' -Actual $parsed.Proxy -Name 'blob proxy parsed'
Assert-Equal -Expected 'localhost;127.*' -Actual $parsed.Bypass -Name 'blob bypass parsed'
Assert-Equal -Expected 'http://127.0.0.1:1080/pac' -Actual $parsed.Pac -Name 'blob PAC parsed'
Assert-Equal -Expected 4 -Actual $parsed.Trailing.Length -Name 'blob trailing bytes preserved'

[byte[]]$clean = New-CleanConnectionBlob -Parsed $parsed -NewFlags ([uint32]1)
$check = ConvertFrom-ConnectionBlob -Bytes $clean
Assert-True -Condition ($null -ne $check) -Name 'cleaned blob parses'
Assert-Equal -Expected 1 -Actual $check.Flags -Name 'cleaned blob flags updated'
Assert-Equal -Expected '' -Actual $check.Proxy -Name 'cleaned blob has no proxy'
Assert-Equal -Expected '' -Actual $check.Pac -Name 'cleaned blob has no PAC'
Assert-Equal -Expected 'localhost;127.*' -Actual $check.Bypass -Name 'cleaned blob keeps bypass list'
Assert-Equal -Expected 4 -Actual $check.Trailing.Length -Name 'cleaned blob keeps trailing bytes'
Assert-Equal -Expected 46 -Actual $check.Version -Name 'cleaned blob keeps version'
Assert-Equal -Expected 3 -Actual $check.Counter -Name 'cleaned blob keeps counter'

[byte[]]$clean9 = New-CleanConnectionBlob -Parsed $parsed -NewFlags ([uint32]9)
$check9 = ConvertFrom-ConnectionBlob -Bytes $clean9
Assert-Equal -Expected 9 -Actual $check9.Flags -Name 'cleaned blob keeps bit 8 (newFlags=9)'

$rawEmpty = New-TestConnectionBlob -Flags 1 -Proxy '' -Bypass '' -Pac ''
$parsedEmpty = ConvertFrom-ConnectionBlob -Bytes $rawEmpty
Assert-Equal -Expected 24 -Actual $parsedEmpty.RawLength -Name 'empty connection blob is 24 bytes (16-byte header + two lengths)'
Assert-True -Condition ($null -eq (ConvertFrom-ConnectionBlob -Bytes ([byte[]](1, 2, 3)))) -Name 'short blob returns null'
$truncated = [byte[]]($raw[0..($raw.Length - 6)])
Assert-True -Condition ($null -eq (ConvertFrom-ConnectionBlob -Bytes $truncated)) -Name 'truncated blob returns null'

# Test-DeadLocalPac
$missingPac = Join-Path $env:TEMP ('netmend-missing-' + [Guid]::NewGuid().ToString('N') + '.pac')
Assert-Equal -Expected $true -Actual (Test-DeadLocalPac -PacUrl $missingPac) -Name 'missing local PAC file is dead'
$existingPac = Join-Path $env:TEMP ('netmend-existing-' + [Guid]::NewGuid().ToString('N') + '.pac')
try {
    [IO.File]::WriteAllText($existingPac, 'function FindProxyForURL(u, h) { return "DIRECT"; }')
    Assert-Equal -Expected $false -Actual (Test-DeadLocalPac -PacUrl $existingPac) -Name 'existing local PAC file is alive'
    Assert-Equal -Expected $false -Actual (Test-DeadLocalPac -PacUrl ('file:///' + ($existingPac -replace '\\', '/'))) -Name 'existing file:// PAC is alive'
} finally {
    if (Test-Path -LiteralPath $existingPac) { Remove-Item -LiteralPath $existingPac -Force -ErrorAction SilentlyContinue }
}
Assert-Equal -Expected $false -Actual (Test-DeadLocalPac -PacUrl 'http://example.com/proxy.pac') -Name 'remote PAC URL is never treated as dead'
Assert-Equal -Expected $false -Actual (Test-DeadLocalPac -PacUrl '') -Name 'empty PAC URL is not dead'

# Admin task summary labels
Assert-Equal -Expected 'پروکسی WinHTTP، تنظیمات DNS' -Actual (Get-AdminTaskPersianSummary -Tasks @('winhttp_reset', 'dns_reset')) -Name 'admin task summary (fa)'
Assert-Equal -Expected 'custom_task' -Actual (Get-AdminTaskPersianSummary -Tasks @('custom_task')) -Name 'unknown admin task passes through'

Remove-Item -LiteralPath $script:AppRoot -Recurse -Force -ErrorAction SilentlyContinue

# ---------------------------------------------------------------------------
Write-Section 'OpenCode proxy repair (src\OpenCode.ps1)'
. (Join-Path $srcDir 'OpenCode.ps1')

function Write-OpenCodeTestService {
    param([string]$Dir, [string]$JsonText)
    if (-not (Test-Path -LiteralPath $Dir)) { New-Item -ItemType Directory -Path $Dir -Force | Out-Null }
    [IO.File]::WriteAllText((Join-Path $Dir 'service.json'), $JsonText, (New-Object System.Text.UTF8Encoding($false)))
}

function Read-OpenCodeTestService {
    param([string]$Dir)
    $raw = [IO.File]::ReadAllText((Join-Path $Dir 'service.json'), [Text.Encoding]::UTF8)
    return ([Netmend.OpenCodeJson]::Parse($raw))
}

function Get-OpenCodeTestTopValue {
    param($Config, [string]$Name)
    if ($null -eq $Config) { return $null }
    $p = $Config.Find($Name, $true)
    if ($null -eq $p) { return $null }
    return [string]$p.Value
}

function Get-OpenCodeTestEnvValue {
    param($Config, [string]$Name)
    if ($null -eq $Config) { return $null }
    $envPair = $Config.Find('env', $true)
    if ($null -eq $envPair) { return $null }
    $p = $envPair.Value.Find($Name, $true)
    if ($null -eq $p) { return $null }
    return [string]$p.Value
}

function Get-OpenCodeTestProxyCount {
    param($Config)
    if ($null -eq $Config) { return 0 }
    $envPair = $Config.Find('env', $true)
    if ($null -eq $envPair) { return 0 }
    return @($envPair.Value.Pairs | Where-Object { $_.Key -match '^(?i)(http|https|all|ftp)_proxy$' }).Count
}

Assert-Equal -Expected 'http://127.0.0.1:40111' -Actual ((ConvertTo-OpenCodeProxyUrl -Value 'http://127.0.0.1:40111').Normalized) -Name 'OpenCode proxy URL: full URL normalized'
$pi = ConvertTo-OpenCodeProxyUrl -Value '127.0.0.1:10809'
Assert-Equal -Expected 'http://127.0.0.1:10809' -Actual $pi.Normalized -Name 'OpenCode proxy URL: host:port defaults to http'
Assert-Equal -Expected 10809 -Actual $pi.Port -Name 'OpenCode proxy URL: port parsed'
$pi = ConvertTo-OpenCodeProxyUrl -Value 'socks5://127.0.0.1:1080'
Assert-Equal -Expected 'socks5://127.0.0.1:1080' -Actual $pi.Normalized -Name 'OpenCode proxy URL: socks5 scheme kept'
Assert-True -Condition ($null -eq (ConvertTo-OpenCodeProxyUrl -Value '')) -Name 'OpenCode proxy URL: empty value rejected'
Assert-True -Condition ($null -eq (ConvertTo-OpenCodeProxyUrl -Value 'not a proxy')) -Name 'OpenCode proxy URL: garbage rejected'

$safe = Protect-OpenCodeProxyLog 'http://alice:sup3rsecretpw@127.0.0.1:40111'
Assert-Equal -Expected 'http://***@127.0.0.1:40111' -Actual $safe -Name 'proxy credentials hidden in logs'
Assert-True -Condition ($safe -notmatch 'sup3rsecretpw') -Name 'proxy password never appears in log text'

# Closed local port must fail fast.
$probeListener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
$probeListener.Start()
$closedPort = ([System.Net.IPEndPoint]$probeListener.LocalEndpoint).Port
$probeListener.Stop()
Assert-Equal -Expected $false -Actual (Test-OpenCodeProxyProbe -ProxyUrl ("http://127.0.0.1:" + $closedPort) -TimeoutMs 800) -Name 'probe rejects a closed local proxy port'

$ocRoot = Join-Path $env:TEMP ('netmend-oc-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$ocDir = Join-Path $ocRoot 'opencode'
$ocBackup = Join-Path $ocRoot 'backups'
$oldOcDirEnv = $env:NETMEND_OPENCODE_DIR
$oldOcNoRestart = $env:NETMEND_OPENCODE_NO_RESTART
try {
    $env:NETMEND_OPENCODE_NO_RESTART = '1'
    New-Item -ItemType Directory -Path $ocBackup -Force | Out-Null
    $script:BackupDir = $ocBackup
    $script:BackupDone = $false
    $script:LogFile = Join-Path $ocRoot 'tests.log'

    $stateMissing = Get-OpenCodeProxyState -ConfigDir $ocDir
    Assert-Equal -Expected $false -Actual $stateMissing.Found -Name 'OpenCode state: missing directory reported as not found'

    $env:NETMEND_OPENCODE_DIR = $ocDir
    $res = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'notfound' -Actual $res.Status -Name 'OpenCode repair: not installed is a no-op'
    Assert-Equal -Expected $false -Actual $res.Changed -Name 'OpenCode repair: not installed reports no change'

    New-Item -ItemType Directory -Path $ocDir -Force | Out-Null
    $res = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'noconfig' -Actual $res.Status -Name 'OpenCode repair: missing service.json is a no-op'

    Write-OpenCodeTestService -Dir $ocDir -JsonText '{ not valid json'
    $res = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'error' -Actual $res.Status -Name 'OpenCode repair: malformed service.json is reported'
    Assert-Equal -Expected '{ not valid json' -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'))) -Name 'OpenCode repair: malformed service.json is left untouched'

    $staleJson = @'
{
  "password": "unit-test-service-password",
  "env": {
    "HTTP_PROXY": "http://127.0.0.1:40111",
    "HTTPS_PROXY": "http://127.0.0.1:40111",
    "http_proxy": "http://127.0.0.1:40111",
    "https_proxy": "http://127.0.0.1:40111",
    "NO_PROXY": "127.0.0.1,localhost,::1",
    "no_proxy": "127.0.0.1,localhost,::1",
    "CUSTOM_FLAG": "keep-me"
  }
}
'@
    Write-OpenCodeTestService -Dir $ocDir -JsonText $staleJson
    $state = Get-OpenCodeProxyState
    Assert-True -Condition ($state.ParseOk -and $state.Entries.Count -eq 4) -Name 'OpenCode state: four proxy entries detected'
    Assert-True -Condition (@($state.Entries | Where-Object { $_.Value -eq 'http://127.0.0.1:40111' }).Count -eq 4) -Name 'OpenCode state: stale proxy value read'

    # Dry run: reports, does not touch the file or create backups.
    $script:DryRun = $true
    $res = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'dryrun-clear' -Actual $res.Status -Name 'OpenCode dry run: stale proxy detected without an active proxy'
    Assert-Equal -Expected $true -Actual $res.Changed -Name 'OpenCode dry run: reports pending change'
    Assert-True -Condition ($res.Message -match '40111') -Name 'OpenCode dry run: message names the stale port'
    Assert-Equal -Expected $staleJson -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'))) -Name 'OpenCode dry run: service.json unchanged'
    Assert-Equal -Expected 0 -Actual (@(Get-ChildItem -LiteralPath $ocBackup -File -ErrorAction SilentlyContinue).Count) -Name 'OpenCode dry run: no backup written'

    # Real run: stale proxy removed, direct access configured.
    $script:DryRun = $false
    $res = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'fixed' -Actual $res.Status -Name 'OpenCode repair: stale proxy removed'
    Assert-Equal -Expected $true -Actual $res.Changed -Name 'OpenCode repair: reports change'
    $saved = Read-OpenCodeTestService -Dir $ocDir
    Assert-Equal -Expected 0 -Actual (Get-OpenCodeTestProxyCount -Config $saved) -Name 'OpenCode repair: all proxy env variables removed'
    Assert-Equal -Expected 'unit-test-service-password' -Actual (Get-OpenCodeTestTopValue -Config $saved -Name 'password') -Name 'OpenCode repair: service password preserved'
    Assert-Equal -Expected '127.0.0.1,localhost,::1' -Actual (Get-OpenCodeTestEnvValue -Config $saved -Name 'NO_PROXY') -Name 'OpenCode repair: NO_PROXY preserved'
    Assert-Equal -Expected '127.0.0.1,localhost,::1' -Actual (Get-OpenCodeTestEnvValue -Config $saved -Name 'no_proxy') -Name 'OpenCode repair: lowercase no_proxy preserved'
    Assert-Equal -Expected 'keep-me' -Actual (Get-OpenCodeTestEnvValue -Config $saved -Name 'CUSTOM_FLAG') -Name 'OpenCode repair: unrelated env preserved'
    Assert-True -Condition (Test-Path -LiteralPath $res.BackupPath -PathType Leaf) -Name 'OpenCode repair: backup file created'
    $backupText = [IO.File]::ReadAllText($res.BackupPath, [Text.Encoding]::UTF8)
    Assert-True -Condition ($backupText -match '40111') -Name 'OpenCode repair: backup keeps the old configuration'
    $newBytes = [IO.File]::ReadAllBytes((Join-Path $ocDir 'service.json'))
    Assert-True -Condition (-not ($newBytes.Length -ge 3 -and $newBytes[0] -eq 0xEF -and $newBytes[1] -eq 0xBB -and $newBytes[2] -eq 0xBF)) -Name 'OpenCode repair: service.json written as UTF-8 without BOM'
    Assert-True -Condition ($res.Message -notmatch 'unit-test-service-password') -Name 'OpenCode repair: service password not leaked in message'

    $res2 = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'clean' -Actual $res2.Status -Name 'OpenCode repair: second run finds nothing to fix'
    Assert-Equal -Expected $false -Actual $res2.Changed -Name 'OpenCode repair: second run reports no change'

    # Real-world shape: only loopback exclusions remain with keys that differ by case.
    $realLikeJson = @'
{
  "password": "unit-test-service-password",
  "env": {
    "NO_PROXY": "127.0.0.1,localhost,::1",
    "no_proxy": "127.0.0.1,localhost,::1",
    "NOTE": "خط فارسی و \"نقل قول\" و \\ اسلش"
  }
}
'@
    Write-OpenCodeTestService -Dir $ocDir -JsonText $realLikeJson
    $stateDup = Get-OpenCodeProxyState
    Assert-True -Condition ($stateDup.ParseOk -and $stateDup.Entries.Count -eq 0) -Name 'OpenCode state: keys differing only by case parse on Windows PowerShell 5.1'
    Assert-Equal -Expected 'خط فارسی و "نقل قول" و \ اسلش' -Actual (Get-OpenCodeTestEnvValue -Config $stateDup.Root -Name 'NOTE') -Name 'OpenCode state: escaped Unicode value decoded'
    $resDup = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'clean' -Actual $resDup.Status -Name 'OpenCode repair: loopback-only config is clean (no case-duplicate parse error)'
    Assert-Equal -Expected $realLikeJson -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'), [Text.Encoding]::UTF8)) -Name 'OpenCode repair: loopback-only config untouched'

    $noEnvJson = @'
{
  "password": "unit-test-service-password"
}
'@
    Write-OpenCodeTestService -Dir $ocDir -JsonText $noEnvJson
    $resNoEnv = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'clean' -Actual $resNoEnv.Status -Name 'OpenCode repair: config without env block is clean'
    Assert-Equal -Expected $noEnvJson -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'), [Text.Encoding]::UTF8)) -Name 'OpenCode repair: config without env block untouched'

    # Active working proxy replaces stale entries.
    Write-OpenCodeTestService -Dir $ocDir -JsonText $staleJson
    $res = Repair-OpenCodeProxy -ActiveProxyUrl 'http://127.0.0.1:10809' -Probe { param($u) return $true }
    Assert-Equal -Expected 'fixed' -Actual $res.Status -Name 'OpenCode repair: stale proxy updated to active proxy'
    $saved = Read-OpenCodeTestService -Dir $ocDir
    foreach ($n in @('HTTP_PROXY', 'HTTPS_PROXY', 'http_proxy', 'https_proxy')) {
        Assert-Equal -Expected 'http://127.0.0.1:10809' -Actual (Get-OpenCodeTestEnvValue -Config $saved -Name $n) -Name ("OpenCode repair: " + $n + " points to the active proxy")
    }
    Assert-Equal -Expected 'unit-test-service-password' -Actual (Get-OpenCodeTestTopValue -Config $saved -Name 'password') -Name 'OpenCode repair: password preserved after update'
    Assert-Equal -Expected 'keep-me' -Actual (Get-OpenCodeTestEnvValue -Config $saved -Name 'CUSTOM_FLAG') -Name 'OpenCode repair: unrelated env preserved after update'
    Assert-Equal -Expected '127.0.0.1,localhost,::1' -Actual (Get-OpenCodeTestEnvValue -Config $saved -Name 'no_proxy') -Name 'OpenCode repair: lowercase no_proxy preserved after update'

    # Matching active proxy: no change, file untouched.
    $before = [IO.File]::ReadAllText((Join-Path $ocDir 'service.json'))
    $res = Repair-OpenCodeProxy -ActiveProxyUrl 'http://127.0.0.1:10809' -Probe { param($u) return $true }
    Assert-Equal -Expected 'ok' -Actual $res.Status -Name 'OpenCode repair: matching active proxy needs no change'
    Assert-Equal -Expected $false -Actual $res.Changed -Name 'OpenCode repair: matching active proxy reports no change'
    Assert-Equal -Expected $before -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'))) -Name 'OpenCode repair: matching config file untouched'

    # A candidate that fails the probe is never written; stale entries are cleared instead.
    Write-OpenCodeTestService -Dir $ocDir -JsonText $staleJson
    $res = Repair-OpenCodeProxy -ActiveProxyUrl 'http://127.0.0.1:10809' -Probe { param($u) return $false }
    Assert-Equal -Expected 'fixed' -Actual $res.Status -Name 'OpenCode repair: unproven active proxy is not used'
    Assert-Equal -Expected 0 -Actual (Get-OpenCodeTestProxyCount -Config (Read-OpenCodeTestService -Dir $ocDir)) -Name 'OpenCode repair: stale proxy cleared when candidate fails probe'

    # A reachable manually configured proxy is kept when no system proxy is active.
    $manualJson = @'
{
  "password": "unit-test-service-password",
  "env": {
    "HTTP_PROXY": "http://127.0.0.1:10809",
    "HTTPS_PROXY": "http://127.0.0.1:10809"
  }
}
'@
    Write-OpenCodeTestService -Dir $ocDir -JsonText $manualJson
    $res = Repair-OpenCodeProxy -Probe { param($u) return ($u -eq 'http://127.0.0.1:10809') }
    Assert-Equal -Expected 'ok' -Actual $res.Status -Name 'OpenCode repair: working manual proxy is kept'
    Assert-Equal -Expected $manualJson -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'))) -Name 'OpenCode repair: working manual proxy file untouched'

    # Credentials in a dead proxy URL are redacted in reports and logs.
    $credJson = @'
{
  "password": "unit-test-service-password",
  "env": {
    "HTTP_PROXY": "http://alice:sup3rsecretpw@127.0.0.1:40111",
    "HTTPS_PROXY": "http://alice:sup3rsecretpw@127.0.0.1:40111"
  }
}
'@
    Write-OpenCodeTestService -Dir $ocDir -JsonText $credJson
    $res = Repair-OpenCodeProxy -Probe { $false }
    Assert-Equal -Expected 'fixed' -Actual $res.Status -Name 'OpenCode repair: dead authenticated proxy removed'
    Assert-True -Condition ($res.Message -notmatch 'sup3rsecretpw' -and $res.Message -match '\*\*\*@127\.0\.0\.1:40111') -Name 'OpenCode repair: credentials redacted in report'
    $testLogText = ''
    if (Test-Path -LiteralPath $script:LogFile) { $testLogText = [IO.File]::ReadAllText($script:LogFile, [Text.Encoding]::UTF8) }
    Assert-True -Condition ($testLogText -notmatch 'sup3rsecretpw') -Name 'OpenCode repair: credentials never written to the log file'
} finally {
    $script:DryRun = $true
    $env:NETMEND_OPENCODE_DIR = $oldOcDirEnv
    $env:NETMEND_OPENCODE_NO_RESTART = $oldOcNoRestart
    Remove-Item -LiteralPath $ocRoot -Recurse -Force -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------------------
Write-Section 'Entry point and end-to-end dry run'

$entry = Join-Path $srcDir 'Netmend.ps1'
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

$verOut = & $psExe -NoProfile -ExecutionPolicy Bypass -File $entry -Version 2>&1 | Out-String
Assert-True -Condition ($verOut -match 'Netmend\s+2\.1\.0') -Name '-Version prints "Netmend 2.1.0"' -Detail $verOut.Trim()

if ($SkipIntegration) {
    Write-Host '  [SKIP] integration dry run (-SkipIntegration)'
} else {
    $homeDir = Join-Path $env:TEMP ('netmend-it-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    $oldHome = $env:NETMEND_HOME
    $oldOcDir = $env:NETMEND_OPENCODE_DIR
    $oldOcNoRestart = $env:NETMEND_OPENCODE_NO_RESTART
    $itOcDir = Join-Path $homeDir 'opencode'
    $itOcSvc = Join-Path $itOcDir 'service.json'
    $itOcStale = '{"password":"it-password","env":{"HTTP_PROXY":"http://127.0.0.1:40111","HTTPS_PROXY":"http://127.0.0.1:40111","http_proxy":"http://127.0.0.1:40111","https_proxy":"http://127.0.0.1:40111","NO_PROXY":"127.0.0.1,localhost,::1"}}'
    try {
        $env:NETMEND_HOME = $homeDir
        New-Item -ItemType Directory -Path $itOcDir -Force | Out-Null
        [IO.File]::WriteAllText($itOcSvc, $itOcStale, (New-Object System.Text.UTF8Encoding($false)))
        $env:NETMEND_OPENCODE_DIR = $itOcDir
        $env:NETMEND_OPENCODE_NO_RESTART = '1'
        $outFile = Join-Path $env:TEMP ('netmend-it-out-' + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.txt')
        $errFile = Join-Path $env:TEMP ('netmend-it-err-' + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.txt')
        $p = Start-Process -FilePath $psExe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $entry + '"'), '-NoGui', '-DryRun', '-NoAuto') -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
        # Cache the handle before the process exits, otherwise Windows PowerShell 5.1 can report an empty ExitCode.
        $null = $p.Handle
        $p.WaitForExit()
        $exitCode = $p.ExitCode
        $p.Dispose()
        $outText = Read-SharedText $outFile
        $errText = Read-SharedText $errFile
        Remove-Item -LiteralPath $outFile, $errFile -Force -ErrorAction SilentlyContinue

        Assert-True -Condition ($exitCode -eq 0 -or $exitCode -eq 1) -Name ("dry run exits 0 or 1 (got " + $exitCode + ")") -Detail $errText.Trim()
        Assert-True -Condition ($outText -match 'SUMMARY exit=\d systemOk=(True|False) dnsOk=(True|False) directOk=(True|False)') -Name 'dry run prints SUMMARY line'
        Assert-True -Condition ($outText -match 'opencode=\S+') -Name 'dry run SUMMARY reports OpenCode status'
        $logDir = Join-Path $homeDir 'logs'
        $logs = @(Get-ChildItem -LiteralPath $logDir -Filter 'run-*.log' -ErrorAction SilentlyContinue)
        Assert-True -Condition ($logs.Count -ge 1) -Name 'dry run writes a run log under NETMEND_HOME\logs'
        if ($logs.Count -ge 1) {
            $logText = [IO.File]::ReadAllText($logs[0].FullName, [Text.Encoding]::UTF8)
            Assert-True -Condition ($logText -match 'RUN START' -and $logText -match 'RUN END') -Name 'run log contains RUN START and RUN END'
            Assert-True -Condition ($logText -match 'DryRun') -Name 'run log records DryRun mode'
            Assert-True -Condition ($logText -match 'OpenCode dry-run') -Name 'dry run logs the stale OpenCode proxy it would fix'
            Assert-True -Condition ($logText -notmatch 'it-password') -Name 'run log never contains the OpenCode service password'
        }
        Assert-Equal -Expected $itOcStale -Actual ([IO.File]::ReadAllText($itOcSvc, [Text.Encoding]::UTF8)) -Name 'dry run leaves the OpenCode service.json untouched'
        Assert-True -Condition ($errText.Trim().Length -eq 0) -Name 'dry run writes nothing to stderr' -Detail $errText.Trim()
    } finally {
        $env:NETMEND_HOME = $oldHome
        $env:NETMEND_OPENCODE_DIR = $oldOcDir
        $env:NETMEND_OPENCODE_NO_RESTART = $oldOcNoRestart
        Remove-Item -LiteralPath $homeDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ---------------------------------------------------------------------------
Write-Section 'Result'

Write-Host ("Passed: " + $script:Passed + "  Failed: " + $script:Failed)
if ($script:Failed -gt 0) {
    Write-Host 'Failures:' -ForegroundColor Red
    foreach ($f in $script:Failures) { Write-Host ("  - " + $f) -ForegroundColor Red }
    exit 1
}
exit 0
