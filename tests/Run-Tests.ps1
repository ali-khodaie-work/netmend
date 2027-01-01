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
    'src\NetmendLauncher.cs',
    'src\Common.ps1',
    'src\Diagnostics.ps1',
    'src\Cleanup.ps1',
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

# The ICO must contain uncompressed DIB frames for small sizes; PNG-only small frames can render
# as a blank white page in Explorer on some Windows builds.
$icoBytes = [IO.File]::ReadAllBytes((Join-Path $assetsDir 'brand\netmend.ico'))
$icoCount = [BitConverter]::ToUInt16($icoBytes, 4)
$icoSmallPng = $false
for ($i = 0; $i -lt $icoCount; $i++) {
    $o = 6 + ($i * 16)
    $w = [int]$icoBytes[$o]; if ($w -eq 0) { $w = 256 }
    $size = [BitConverter]::ToUInt32($icoBytes, $o + 8)
    $off = [BitConverter]::ToUInt32($icoBytes, $o + 12)
    if ($w -le 48 -and $size -ge 4 -and $icoBytes[$off] -eq 0x89 -and $icoBytes[$off + 1] -eq 0x50) { $icoSmallPng = $true }
}
Assert-True -Condition (-not $icoSmallPng) -Name 'icon small frames are DIB (not PNG)'

# ---------------------------------------------------------------------------
Write-Section 'Launcher compile (C# 5 / .NET Framework)'

$cscPath = @(
    (Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
    (Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe')
) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if ($cscPath) {
    $launcherOut = Join-Path $env:TEMP ('netmend-launcher-' + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.exe')
    $launcherLog = & $cscPath /nologo /target:winexe /optimize+ /codepage:65001 ('/win32icon:' + (Join-Path $assetsDir 'brand\netmend.ico')) /r:System.Windows.Forms.dll ('/out:' + $launcherOut) (Join-Path $srcDir 'NetmendLauncher.cs') 2>&1
    $launcherOk = ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $launcherOut -PathType Leaf))
    Assert-True -Condition $launcherOk -Name 'NetmendLauncher.cs compiles to a WinExe' -Detail (($launcherLog | Out-String).Trim())
    if (Test-Path -LiteralPath $launcherOut) { Remove-Item -LiteralPath $launcherOut -Force -ErrorAction SilentlyContinue }
} else {
    Write-Host '  [SKIP] NetmendLauncher.cs compile (csc.exe not found)'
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
. (Join-Path $srcDir 'Cleanup.ps1')
. (Join-Path $srcDir 'Admin.ps1')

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
Assert-Equal -Expected 'پروکسی WinHTTP، متغیرهای پروکسی سیستم، قاعده‌های پورت‌پروکسی ویندوز، تنظیمات DNS' -Actual (Get-AdminTaskPersianSummary -Tasks @('winhttp_reset', 'machine_env', 'portproxy_reset', 'dns_reset')) -Name 'admin task summary includes portproxy (fa)'

Write-Section 'Full proxy cleanup (src\Cleanup.ps1, src\Admin.ps1)'

# Endpoint parsing: URL userinfo, URL schemes and default ports
$ep = @(Get-ProxyEndpoints -ProxyString 'http://alice:sup3rsecretpw@127.0.0.1:8888/path')
Assert-Equal -Expected 1 -Actual $ep.Count -Name 'URL endpoint with credentials parsed'
Assert-Equal -Expected '127.0.0.1' -Actual $ep[0].Host -Name 'URL credentials not treated as host'
Assert-Equal -Expected 8888 -Actual $ep[0].Port -Name 'URL endpoint with credentials keeps port'
Assert-Equal -Expected 'http' -Actual $ep[0].Scheme -Name 'URL endpoint scheme captured'
$ep = @(Get-ProxyEndpoints -ProxyString 'socks5://user:pass@[::1]:1080/')
Assert-Equal -Expected '::1' -Actual $ep[0].Host -Name 'socks5 URL IPv6 host parsed without credentials'
Assert-Equal -Expected 1080 -Actual $ep[0].Port -Name 'socks5 URL IPv6 port parsed'
Assert-Equal -Expected $true -Actual $ep[0].IsLoopback -Name 'socks5 URL IPv6 loopback detected'
$ep = @(Get-ProxyEndpoints -ProxyString 'http://proxy.example/')
Assert-Equal -Expected 80 -Actual $ep[0].Port -Name 'http:// URL without port defaults to 80'
$ep = @(Get-ProxyEndpoints -ProxyString 'https://proxy.example/')
Assert-Equal -Expected 443 -Actual $ep[0].Port -Name 'https:// URL without port defaults to 443'
$ep = @(Get-ProxyEndpoints -ProxyString 'http=user:pass@proxy.example')
Assert-Equal -Expected 'proxy.example' -Actual $ep[0].Host -Name 'scheme=userinfo@host parsed without credentials'
Assert-Equal -Expected 80 -Actual $ep[0].Port -Name 'scheme=http userinfo endpoint defaults to 80'

# Credential masking
Assert-Equal -Expected 'http://***@127.0.0.1:40111' -Actual (Protect-ProxyCredentials -Text 'http://alice:sup3rsecretpw@127.0.0.1:40111') -Name 'proxy credentials hidden in URL'
Assert-Equal -Expected 'http=***@proxy.example:8080;https=***@proxy.example:8443' -Actual (Protect-ProxyCredentials -Text 'http=alice:pw@proxy.example:8080;https=bob:pw2@proxy.example:8443') -Name 'proxy credentials hidden in scheme= list'
Assert-Equal -Expected '***@127.0.0.1:8080' -Actual (Protect-ProxyCredentials -Text 'alice:pw@127.0.0.1:8080') -Name 'bare userinfo@host proxy credentials hidden'
Assert-Equal -Expected 'https://***@pac.example/proxy.pac' -Actual (Protect-ProxyCredentials -Text 'https://carol:pacsecret@pac.example/proxy.pac') -Name 'PAC URL credentials hidden'
Assert-Equal -Expected 'http://127.0.0.1:8080' -Actual (Protect-ProxyCredentials -Text 'http://127.0.0.1:8080') -Name 'credential-free proxy unchanged'
Assert-Equal -Expected '' -Actual (Protect-ProxyCredentials -Text '') -Name 'empty proxy text stays empty'

# Address labels
$labels = @(Get-ProxyAddressLabels -Value 'http=127.0.0.1:8080;https=127.0.0.1:8443')
Assert-Equal -Expected '127.0.0.1:8080|127.0.0.1:8443' -Actual ($labels -join '|') -Name 'labels from scheme= proxy list'
$labels = @(Get-ProxyAddressLabels -Value 'http://alice:sup3rsecretpw@127.0.0.1:8888/path')
Assert-Equal -Expected '127.0.0.1:8888' -Actual ($labels -join '|') -Name 'label from URL with credentials has no credentials'
$labels = @(Get-ProxyAddressLabels -Value 'http=127.0.0.1:8080;https=127.0.0.1:8080')
Assert-Equal -Expected '127.0.0.1:8080' -Actual ($labels -join '|') -Name 'duplicate labels deduplicated'
$labels = @(Get-ProxyAddressLabels -Value '[::1]:7890')
Assert-Equal -Expected '[::1]:7890' -Actual ($labels -join '|') -Name 'IPv6 label is bracketed'
Assert-Equal -Expected '127.0.0.1:8080' -Actual (Format-ProxyHostPort -HostName '127.0.0.1' -Port 8080) -Name 'Format-ProxyHostPort host:port'
Assert-Equal -Expected '[2001:db8::1]:443' -Actual (Format-ProxyHostPort -HostName '2001:db8::1' -Port 443) -Name 'Format-ProxyHostPort brackets IPv6'
Assert-Equal -Expected '' -Actual (Format-ProxyHostPort -HostName '' -Port 0) -Name 'Format-ProxyHostPort empty host'

# Findings formatting: exact user-facing sentence and dry-run honesty
$findings = New-ProxyCleanupFindings
Add-ProxyCleanupAddress -Findings $findings -Address '127.0.0.1:10810' -Kind 'proxy' -Source 'src1' -LogDetail 'detail1'
Add-ProxyCleanupAddress -Findings $findings -Address '127.0.0.1:10810' -Kind 'proxy' -Source 'src2' -LogDetail 'detail2'
Add-ProxyCleanupAddress -Findings $findings -Address 'http://pac.example/proxy.pac' -Kind 'pac' -Source 'pac-src' -LogDetail 'pac detail'
Assert-Equal -Expected 2 -Actual $findings.Addresses.Count -Name 'findings merge duplicate addresses'
Assert-Equal -Expected 2 -Actual @($findings.Addresses[0].Sources).Count -Name 'findings merge sources'
Assert-Equal -Expected 2 -Actual @($findings.Addresses[0].Details).Count -Name 'findings merge log details'
$realLines = @(Get-ProxyCleanupReportLines -Findings $findings -DryRun $false)
Assert-Equal -Expected 2 -Actual $realLines.Count -Name 'report line per unique address'
Assert-Equal -Expected 'آدرس پروکسی قدیمی 127.0.0.1:10810 از تنظیمات ویندوز پاک شد.' -Actual $realLines[0] -Name 'real cleanup report uses exact sample sentence'
Assert-Equal -Expected 'آدرس PAC قدیمی http://pac.example/proxy.pac از تنظیمات ویندوز پاک شد.' -Actual $realLines[1] -Name 'real cleanup report names old PAC URL'
$dryLines = @(Get-ProxyCleanupReportLines -Findings $findings -DryRun $true)
Assert-Equal -Expected 'آدرس پروکسی قدیمی 127.0.0.1:10810 در تنظیمات ویندوز پیدا شد؛ در حالت آزمایشی پاک نشد.' -Actual $dryLines[0] -Name 'dry-run report never claims removal'
Assert-Equal -Expected 'آدرس PAC قدیمی http://pac.example/proxy.pac در تنظیمات ویندوز پیدا شد؛ در حالت آزمایشی پاک نشد.' -Actual $dryLines[1] -Name 'dry-run PAC report never claims removal'
$realLog = @(Get-ProxyCleanupLogLines -Findings $findings -DryRun $false)
Assert-True -Condition ($realLog[0] -clike 'Old proxy address 127.0.0.1:10810: removed from Windows settings*') -Name 'cleanup log records removed proxy address'
Assert-True -Condition ($realLog[0] -match 'src1' -and $realLog[0] -match 'src2' -and $realLog[0] -match 'detail1' -and $realLog[0] -match 'detail2') -Name 'cleanup log includes merged provenance details'
$dryLog = @(Get-ProxyCleanupLogLines -Findings $findings -DryRun $true)
Assert-True -Condition ($dryLog[0] -clike '*found (dry-run, not removed)*') -Name 'dry-run cleanup log never claims removal'

# Notes (flags without addresses)
$noteFindings = New-ProxyCleanupFindings
Add-ProxyCleanupNote -Findings $noteFindings -Key 'k1' -RealText 'تنظیم آزمایش' -DryText 'تنظیم آزمایشی' -Source 's' -LogDetail 'd'
Add-ProxyCleanupNote -Findings $noteFindings -Key 'k1' -RealText 'تکراری' -DryText 'تکراری' -Source 's2' -LogDetail 'd2'
Assert-Equal -Expected 1 -Actual $noteFindings.Notes.Count -Name 'notes with same key are deduplicated'
Assert-Equal -Expected 'تنظیم آزمایش.' -Actual (@(Get-ProxyCleanupReportLines -Findings $noteFindings -DryRun $false))[0] -Name 'note report adds trailing period'
Assert-Equal -Expected 'تنظیم آزمایشی.' -Actual (@(Get-ProxyCleanupReportLines -Findings $noteFindings -DryRun $true))[0] -Name 'note dry report uses dry wording'
$noteLog = @(Get-ProxyCleanupLogLines -Findings $noteFindings -DryRun $true)
Assert-True -Condition ($noteLog[0] -clike '*found (dry-run, not removed)*') -Name 'note log has honest dry-run state'

# Pure user cleanup plan: dirty settings, blobs and env
$blobDirty = New-TestConnectionBlob -Flags 3 -Proxy 'http://alice:sup3rsecretpw@127.0.0.1:10810' -Bypass 'localhost;127.*' -Pac 'http://pac.example/proxy.pac' -Trailing ([byte[]](9, 8))
$dirtySettings = [PSCustomObject]@{ ProxyEnable = 1; ProxyServer = 'http=127.0.0.1:8080;https=127.0.0.1:8443'; AutoConfigURL = 'https://carol:pacsecret@pac.example/proxy.pac' }
$dirtyConnections = @(
    [PSCustomObject]@{ Name = 'DefaultConnectionSettings'; Bytes = $blobDirty },
    [PSCustomObject]@{ Name = 'CleanOne'; Bytes = (New-TestConnectionBlob -Flags 1 -Proxy '' -Bypass 'localhost' -Pac '') }
)
$dirtyEnv = @(
    [PSCustomObject]@{ Name = 'HTTP_PROXY'; Value = 'http://bob:envsecret@proxy.example:3128'; Scope = 'User' },
    [PSCustomObject]@{ Name = 'HTTPS_PROXY'; Value = 'http://127.0.0.1:10810'; Scope = 'User' }
)
$planDirty = Get-UserProxyCleanupPlan -Settings $dirtySettings -Connections $dirtyConnections -EnvVars $dirtyEnv
Assert-Equal -Expected $true -Actual $planDirty.WouldChange -Name 'dirty plan proposes changes'
Assert-Equal -Expected $true -Actual $planDirty.TopChanged -Name 'dirty plan changes top-level WinINET'
Assert-Equal -Expected $true -Actual $planDirty.BlobsChanged -Name 'dirty plan changes connection blobs'
Assert-Equal -Expected $true -Actual $planDirty.EnvChanged -Name 'dirty plan changes user env vars'
Assert-Equal -Expected 3 -Actual @($planDirty.TopChanges).Count -Name 'dirty plan clears ProxyServer, AutoConfigURL and ProxyEnable'
Assert-Equal -Expected 'ProxyServer|AutoConfigURL|ProxyEnable' -Actual (@($planDirty.TopChanges | ForEach-Object { $_.Name }) -join '|') -Name 'top-level change order and names'
Assert-Equal -Expected 0 -Actual (@($planDirty.TopChanges | Where-Object { $_.Name -eq 'ProxyEnable' }))[0].Value -Name 'ProxyEnable cleared to 0'
Assert-Equal -Expected '' -Actual (@($planDirty.TopChanges | Where-Object { $_.Name -eq 'ProxyServer' }))[0].Value -Name 'ProxyServer cleared to empty string'
Assert-Equal -Expected '' -Actual (@($planDirty.TopChanges | Where-Object { $_.Name -eq 'AutoConfigURL' }))[0].Value -Name 'AutoConfigURL cleared to empty string'
Assert-Equal -Expected 1 -Actual @($planDirty.BlobWrites).Count -Name 'only dirty connection blob is rewritten'
Assert-Equal -Expected 'DefaultConnectionSettings' -Actual $planDirty.BlobWrites[0].Name -Name 'rewritten blob name'
$rebuilt = ConvertFrom-ConnectionBlob -Bytes ([byte[]]$planDirty.BlobWrites[0].Bytes)
Assert-Equal -Expected 1 -Actual $rebuilt.Flags -Name 'rebuilt blob flags are direct'
Assert-Equal -Expected '' -Actual $rebuilt.Proxy -Name 'rebuilt blob proxy cleared'
Assert-Equal -Expected '' -Actual $rebuilt.Pac -Name 'rebuilt blob PAC cleared'
Assert-Equal -Expected 'localhost;127.*' -Actual $rebuilt.Bypass -Name 'rebuilt blob bypass preserved'
Assert-Equal -Expected 2 -Actual $rebuilt.Trailing.Length -Name 'rebuilt blob trailing bytes preserved'
Assert-Equal -Expected 3 -Actual $rebuilt.Counter -Name 'rebuilt blob counter preserved'
Assert-Equal -Expected 'HTTP_PROXY|HTTPS_PROXY' -Actual (@($planDirty.EnvNames) -join '|') -Name 'proxy env var names selected for removal'
Assert-Equal -Expected 6 -Actual $planDirty.Findings.Addresses.Count -Name 'dirty plan reports six unique addresses'
Assert-Equal -Expected '127.0.0.1:8080|127.0.0.1:8443|https://***@pac.example/proxy.pac|127.0.0.1:10810|http://pac.example/proxy.pac|proxy.example:3128' -Actual (@($planDirty.Findings.Addresses | ForEach-Object { $_.Address }) -join '|') -Name 'dirty plan labels are credential-free and deduplicated'
$item10810 = @($planDirty.Findings.Addresses | Where-Object { $_.Address -eq '127.0.0.1:10810' })[0]
Assert-Equal -Expected 2 -Actual @($item10810.Sources).Count -Name 'same address from blob and env merged into one sentence'
Assert-Equal -Expected 'proxy' -Actual $item10810.Kind -Name 'merged blob/env item stays a proxy address'
$planRealLines = @(Get-ProxyCleanupReportLines -Findings $planDirty.Findings -DryRun $false)
Assert-True -Condition (@($planRealLines | Where-Object { $_ -eq 'آدرس پروکسی قدیمی 127.0.0.1:10810 از تنظیمات ویندوز پاک شد.' }).Count -eq 1) -Name 'dirty plan emits sample sentence exactly once for 10810'
$planLogText = (@(Get-ProxyCleanupLogLines -Findings $planDirty.Findings -DryRun $false) -join "`n")
$planReportText = ($planRealLines -join "`n")
Assert-True -Condition ($planLogText -notmatch 'sup3rsecretpw' -and $planLogText -notmatch 'envsecret' -and $planLogText -notmatch 'pacsecret') -Name 'dirty plan log lines never contain credentials'
Assert-True -Condition ($planLogText -match '\*\*\*@' -and $planReportText -notmatch 'sup3rsecretpw' -and $planReportText -notmatch 'pacsecret') -Name 'dirty plan report hides credentials'
Assert-True -Condition ($planReportText -match 'https://\*\*\*@pac\.example/proxy\.pac') -Name 'dirty plan masks PAC credentials in report'

# Clean state and edge cases
$planClean = Get-UserProxyCleanupPlan -Settings ([PSCustomObject]@{ ProxyEnable = 0; ProxyServer = ''; AutoConfigURL = '' }) -Connections @([PSCustomObject]@{ Name = 'DefaultConnectionSettings'; Bytes = (New-TestConnectionBlob -Flags 1 -Proxy '' -Bypass 'localhost' -Pac '') }) -EnvVars @()
Assert-Equal -Expected $false -Actual $planClean.WouldChange -Name 'clean plan proposes no changes'
Assert-Equal -Expected 0 -Actual $planClean.Findings.Addresses.Count -Name 'clean plan finds no addresses'
Assert-Equal -Expected 0 -Actual $planClean.Findings.Notes.Count -Name 'clean plan finds no notes'
$planDisabled = Get-UserProxyCleanupPlan -Settings ([PSCustomObject]@{ ProxyEnable = 0; ProxyServer = '127.0.0.1:9999'; AutoConfigURL = '' }) -Connections @() -EnvVars @()
Assert-Equal -Expected $true -Actual $planDisabled.WouldChange -Name 'disabled proxy address is still removed'
Assert-Equal -Expected 1 -Actual @($planDisabled.TopChanges).Count -Name 'disabled proxy only clears ProxyServer'
Assert-Equal -Expected '127.0.0.1:9999' -Actual $planDisabled.Findings.Addresses[0].Address -Name 'disabled proxy address reported'
$planEnableOnly = Get-UserProxyCleanupPlan -Settings ([PSCustomObject]@{ ProxyEnable = 1; ProxyServer = ''; AutoConfigURL = '' }) -Connections @() -EnvVars @()
Assert-Equal -Expected $true -Actual $planEnableOnly.WouldChange -Name 'ProxyEnable without address is turned off'
Assert-Equal -Expected 'تنظیم پروکسی فعال بدون آدرس در تنظیمات ویندوز خاموش شد.' -Actual (@(Get-ProxyCleanupReportLines -Findings $planEnableOnly.Findings -DryRun $false))[0] -Name 'ProxyEnable-only cleanup has a real report note'
Assert-Equal -Expected 'تنظیم پروکسی فعال بدون آدرس در تنظیمات ویندوز پیدا شد؛ در حالت آزمایشی خاموش نشد.' -Actual (@(Get-ProxyCleanupReportLines -Findings $planEnableOnly.Findings -DryRun $true))[0] -Name 'ProxyEnable-only cleanup has an honest dry note'
$blobFlagOnly = New-TestConnectionBlob -Flags 3 -Proxy '' -Bypass 'localhost' -Pac ''
$planFlagOnly = Get-UserProxyCleanupPlan -Settings $null -Connections @([PSCustomObject]@{ Name = 'SavedLegacySettings'; Bytes = $blobFlagOnly }) -EnvVars @()
Assert-Equal -Expected $true -Actual $planFlagOnly.WouldChange -Name 'flag-only blob is cleaned'
Assert-Equal -Expected 1 -Actual $planFlagOnly.Findings.Notes.Count -Name 'flag-only blob creates a note'
Assert-Equal -Expected 'تنظیم پروکسی اتصال «SavedLegacySettings» بدون آدرس پاک شد.' -Actual (@(Get-ProxyCleanupReportLines -Findings $planFlagOnly.Findings -DryRun $false))[0] -Name 'flag-only blob has a real report note'
Assert-Equal -Expected 1 -Actual (ConvertFrom-ConnectionBlob -Bytes ([byte[]]$planFlagOnly.BlobWrites[0].Bytes)).Flags -Name 'flag-only blob rewritten with direct flags'
$blobAuto = New-TestConnectionBlob -Flags 11 -Proxy '127.0.0.1:1080' -Bypass '' -Pac ''
$planAuto = Get-UserProxyCleanupPlan -Settings $null -Connections @([PSCustomObject]@{ Name = 'AutoDetectBlob'; Bytes = $blobAuto }) -EnvVars @()
Assert-Equal -Expected 9 -Actual (ConvertFrom-ConnectionBlob -Bytes ([byte[]]$planAuto.BlobWrites[0].Bytes)).Flags -Name 'auto-detect bit preserved in cleaned blob'
$planBad = Get-UserProxyCleanupPlan -Settings $null -Connections @([PSCustomObject]@{ Name = 'BrokenBlob'; Bytes = ([byte[]](1, 2, 3)) }) -EnvVars @()
Assert-Equal -Expected $false -Actual $planBad.WouldChange -Name 'unparseable blob is left untouched'
Assert-Equal -Expected 1 -Actual @($planBad.Warnings).Count -Name 'unparseable blob produces a warning'
$planEmptyEnv = Get-UserProxyCleanupPlan -Settings $null -Connections @() -EnvVars @([PSCustomObject]@{ Name = 'HTTP_PROXY'; Value = '   '; Scope = 'User' })
Assert-Equal -Expected $false -Actual $planEmptyEnv.WouldChange -Name 'blank proxy env var is ignored'

# Env / WinHTTP findings helpers
$envFindings = New-ProxyCleanupFindings
Add-ProxyEnvFindings -Findings $envFindings -EnvVars @([PSCustomObject]@{ Name = 'HTTP_PROXY'; Value = 'http://u:machinepw@10.0.0.1:8080' }) -ScopeLabel 'سیستم' -LogScope 'machine'
Assert-Equal -Expected 'آدرس پروکسی قدیمی 10.0.0.1:8080 از تنظیمات ویندوز پاک شد.' -Actual (@(Get-ProxyCleanupReportLines -Findings $envFindings -DryRun $false))[0] -Name 'machine env cleanup report line'
Assert-Equal -Expected 'متغیر محیطی سیستم HTTP_PROXY' -Actual @($envFindings.Addresses[0].Sources)[0] -Name 'machine env source label'
Assert-Equal -Expected 'machine env HTTP_PROXY=http://***@10.0.0.1:8080' -Actual @($envFindings.Addresses[0].Details)[0] -Name 'machine env log detail masks credentials'
$noAddrWinHttp = New-ProxyCleanupFindings
Add-WinHttpCleanupFindings -Findings $noAddrWinHttp -WinHttpState ([PSCustomObject]@{ Ok = $true; IsDirect = $false; ProxyString = ''; IsDeadLoopback = $false })
Assert-Equal -Expected 'تنظیم پروکسی WinHTTP بدون آدرس پاک شد.' -Actual (@(Get-ProxyCleanupReportLines -Findings $noAddrWinHttp -DryRun $false))[0] -Name 'WinHTTP without address gets a report note'
Assert-Equal -Expected 'تنظیم پروکسی WinHTTP بدون آدرس در حالت آزمایشی پاک نشد.' -Actual (@(Get-ProxyCleanupReportLines -Findings $noAddrWinHttp -DryRun $true))[0] -Name 'WinHTTP without address gets an honest dry note'

# Portproxy output parsing (netsh interface portproxy show all)
$portShow = @'
Listen on ipv4:             Connect to ipv4:

Address         Port        Address         Port
--------------- ----------  --------------- ----------
0.0.0.0         8080        127.0.0.1       80
127.0.0.1       8081        10.0.0.5        3128

Listen on ipv4:             Connect to ipv6:

Address         Port        Address         Port
--------------- ----------  --------------- ----------
0.0.0.0         8443        2001:db8::1     443

Listen on ipv6:             Connect to ipv4:

Address         Port        Address         Port
--------------- ----------  --------------- ----------
::              9000        127.0.0.1       9001

Listen on ipv6:             Connect to ipv6:

Address         Port        Address         Port
--------------- ----------  --------------- ----------
::1             9443        2001:db8::2     443
'@
$portRules = @(ConvertFrom-PortProxyShowOutput -Text $portShow)
Assert-Equal -Expected 5 -Actual $portRules.Count -Name 'portproxy parser reads all four family sections'
Assert-Equal -Expected '0.0.0.0' -Actual $portRules[0].ListenAddress -Name 'portproxy listen address parsed'
Assert-Equal -Expected 8080 -Actual $portRules[0].ListenPort -Name 'portproxy listen port parsed'
Assert-Equal -Expected '127.0.0.1' -Actual $portRules[0].ConnectAddress -Name 'portproxy connect address parsed'
Assert-Equal -Expected 80 -Actual $portRules[0].ConnectPort -Name 'portproxy connect port parsed'
Assert-Equal -Expected 'ipv4|ipv4' -Actual ($portRules[0].ListenFamily + '|' + $portRules[0].ConnectFamily) -Name 'portproxy v4-to-v4 family parsed'
Assert-Equal -Expected '0.0.0.0:8080 → 127.0.0.1:80' -Actual $portRules[0].Summary -Name 'portproxy rule summary'
Assert-Equal -Expected 'ipv4|ipv6' -Actual ($portRules[2].ListenFamily + '|' + $portRules[2].ConnectFamily) -Name 'portproxy v4-to-v6 family parsed'
Assert-Equal -Expected '[2001:db8::1]:443' -Actual $portRules[2].ConnectText -Name 'portproxy IPv6 connect text bracketed'
Assert-Equal -Expected 'ipv6|ipv4' -Actual ($portRules[3].ListenFamily + '|' + $portRules[3].ConnectFamily) -Name 'portproxy v6-to-v4 family parsed'
Assert-Equal -Expected '[::]:9000' -Actual $portRules[3].ListenText -Name 'portproxy IPv6 wildcard listen text'
Assert-Equal -Expected '[2001:db8::2]:443' -Actual $portRules[4].ConnectText -Name 'portproxy v6-to-v6 connect text'
Assert-Equal -Expected 0 -Actual @(ConvertFrom-PortProxyShowOutput -Text '').Count -Name 'empty portproxy output yields no rules'
Assert-Equal -Expected 0 -Actual @(ConvertFrom-PortProxyShowOutput -Text "Listen on ipv4:`r`nAddress Port Address Port`r`n").Count -Name 'portproxy header-only output yields no rules'
$portFindings = New-ProxyCleanupFindings
Add-PortProxyCleanupFindings -Findings $portFindings -Rules @($portRules[0], $portRules[4])
$portLines = @(Get-ProxyCleanupReportLines -Findings $portFindings -DryRun $false)
Assert-Equal -Expected 2 -Actual $portLines.Count -Name 'portproxy findings emit one line per rule'
Assert-Equal -Expected 'آدرس پروکسی قدیمی 0.0.0.0:8080 از تنظیمات ویندوز پاک شد.' -Actual $portLines[0] -Name 'portproxy cleanup uses sample sentence'
Assert-Equal -Expected 'آدرس پروکسی قدیمی [::1]:9443 از تنظیمات ویندوز پاک شد.' -Actual $portLines[1] -Name 'portproxy IPv6 cleanup uses bracketed label'
$portLogText = (@(Get-ProxyCleanupLogLines -Findings $portFindings -DryRun $false) -join "`n")
Assert-True -Condition ($portLogText.Contains('portproxy 0.0.0.0:8080 -> 127.0.0.1:80 (listen ipv4, connect ipv4)')) -Name 'portproxy log detail records mapping and families'

# Pending proxy admin tasks (pure decision helper)
$winDirect = [PSCustomObject]@{ Ok = $true; IsDirect = $true }
$winProxied = [PSCustomObject]@{ Ok = $true; IsDirect = $false }
$winBroken = [PSCustomObject]@{ Ok = $false; IsDirect = $false }
Assert-Equal -Expected 0 -Actual @(Get-PendingProxyAdminTasks -WinHttpState $winDirect -MachineEnvVars @() -PortProxyRules @()).Count -Name 'no pending proxy admin tasks on clean system'
$pendingAll = @(Get-PendingProxyAdminTasks -WinHttpState $winProxied -MachineEnvVars @([PSCustomObject]@{ Name = 'HTTP_PROXY'; Value = 'http://proxy.example:8080' }) -PortProxyRules @($portRules[0]))
Assert-Equal -Expected 'winhttp_reset|machine_env|portproxy_reset' -Actual ($pendingAll -join '|') -Name 'all proxy admin cleanup tasks selected regardless of liveness'
Assert-Equal -Expected 0 -Actual @(Get-PendingProxyAdminTasks -WinHttpState $winBroken -MachineEnvVars @([PSCustomObject]@{ Name = 'HTTP_PROXY'; Value = '   ' }) -PortProxyRules @()).Count -Name 'broken WinHTTP probe and blank machine env produce no tasks'
Assert-Equal -Expected 'machine_env' -Actual (@(Get-PendingProxyAdminTasks -WinHttpState $winDirect -MachineEnvVars @([PSCustomObject]@{ Name = 'HTTPS_PROXY'; Value = 'socks5://127.0.0.1:1080' }) -PortProxyRules @()) -join '|') -Name 'live machine proxy env still requires cleanup'

# WinHTTP output parser (locale tolerant)
$whParseDirect = ConvertFrom-WinHttpShowProxyOutput -Text "Current WinHTTP proxy settings:`r`n`r`n    Direct access (no proxy server).`r`n"
Assert-True -Condition ($whParseDirect.Ok -and $whParseDirect.IsDirect -and $whParseDirect.ProxyString -eq '') -Name 'WinHTTP parser: English direct output'
$whParseProxy = ConvertFrom-WinHttpShowProxyOutput -Text "Current WinHTTP proxy settings:`r`n`r`n    Proxy Server(s) : 127.0.0.1:10810`r`n    Bypass List     : <local>`r`n"
Assert-True -Condition ($whParseProxy.Ok -and -not $whParseProxy.IsDirect -and $whParseProxy.ProxyString -eq '127.0.0.1:10810') -Name 'WinHTTP parser: proxy server extracted'
$whParseLocalizedDirect = ConvertFrom-WinHttpShowProxyOutput -Text "تنظیمات پروکسی فعلی WinHTTP:`r`n`r`n    دسترسی مستقیم (بدون سرور پروکسی).`r`n"
Assert-True -Condition ($whParseLocalizedDirect.Ok -and $whParseLocalizedDirect.IsDirect -and $whParseLocalizedDirect.ProxyString -eq '') -Name 'WinHTTP parser: localized direct output treated as direct'
$whParseLocalizedProxy = ConvertFrom-WinHttpShowProxyOutput -Text "تنظیمات پروکسی فعلی WinHTTP:`r`n`r`n    سرور پروکسی: http=127.0.0.1:1080;https=127.0.0.1:1080`r`n"
Assert-True -Condition ($whParseLocalizedProxy.Ok -and -not $whParseLocalizedProxy.IsDirect -and $whParseLocalizedProxy.ProxyString -match '127\.0\.0\.1:1080') -Name 'WinHTTP parser: localized proxy endpoint extracted'
Assert-Equal -Expected $false -Actual (ConvertFrom-WinHttpShowProxyOutput -Text '').Ok -Name 'WinHTTP parser: empty output is not ok'

# Admin result relay and task result shape
$nrDefault = New-TaskResult -Task 'x' -Status 'ok' -Message 'm'
Assert-Equal -Expected 0 -Actual @($nrDefault.Lines).Count -Name 'New-TaskResult defaults to no lines'
$nrLines = New-TaskResult -Task 'x' -Status 'ok' -Message 'm' -Lines @('a', 'b')
Assert-Equal -Expected 'a|b' -Actual (@($nrLines.Lines) -join '|') -Name 'New-TaskResult carries relay lines'
$fakeWinHttp = [PSCustomObject]@{ Ok = $true; IsDirect = $false; ProxyString = 'http://alice:adm1nsecret@127.0.0.1:10810'; IsDeadLoopback = $false }
$adminFindings = New-ProxyCleanupFindings
Add-WinHttpCleanupFindings -Findings $adminFindings -WinHttpState $fakeWinHttp
$taskResult = Write-ProxyCleanupAdminResult -Findings $adminFindings -Task 'winhttp_reset' -Message 'done'
Assert-Equal -Expected 'ok' -Actual $taskResult.Status -Name 'admin cleanup result status ok'
Assert-Equal -Expected 1 -Actual @($taskResult.Lines).Count -Name 'admin cleanup result returns report lines for parent relay'
Assert-Equal -Expected 'آدرس پروکسی قدیمی 127.0.0.1:10810 از تنظیمات ویندوز پاک شد.' -Actual $taskResult.Lines[0] -Name 'admin cleanup relay line uses exact sample sentence'
$adminLogText = [IO.File]::ReadAllText($script:LogFile, [Text.Encoding]::UTF8)
Assert-True -Condition ($adminLogText -match 'Old proxy address 127\.0\.0\.1:10810: removed from Windows settings') -Name 'admin cleanup log records removed address'
Assert-True -Condition ($adminLogText -notmatch 'adm1nsecret') -Name 'admin cleanup log masks proxy credentials'

# Process-inherited proxy variables are cleared for this run only
$savedProcessProxy = @()
$procVars = [Environment]::GetEnvironmentVariables([EnvironmentVariableTarget]::Process)
foreach ($k in $procVars.Keys) {
    if ([string]$k -match '(?i)^(http|https|all|ftp|socks|ws|wss)_proxy$') { $savedProcessProxy += [PSCustomObject]@{ Name = [string]$k; Value = [string]$procVars[$k] } }
}
$proxyEnvNames = @('HTTP_PROXY', 'http_proxy', 'HTTPS_PROXY', 'https_proxy', 'ALL_PROXY', 'all_proxy', 'FTP_PROXY', 'ftp_proxy', 'SOCKS_PROXY', 'socks_proxy', 'WS_PROXY', 'ws_proxy', 'WSS_PROXY', 'wss_proxy')
try {
    foreach ($n in $proxyEnvNames) { if ([Environment]::GetEnvironmentVariable($n, [EnvironmentVariableTarget]::Process)) { [Environment]::SetEnvironmentVariable($n, $null, [EnvironmentVariableTarget]::Process) } }
    [Environment]::SetEnvironmentVariable('HTTP_PROXY', 'http://alice:procsecret@127.0.0.1:10808', [EnvironmentVariableTarget]::Process)
    [Environment]::SetEnvironmentVariable('https_proxy', 'http://127.0.0.1:10809', [EnvironmentVariableTarget]::Process)
    $noBefore = [Environment]::GetEnvironmentVariable('NO_PROXY', [EnvironmentVariableTarget]::Process)
    $cleared = @(Clear-InheritedProxyEnv)
    Assert-Equal -Expected 2 -Actual $cleared.Count -Name 'inherited process proxy vars cleared for this run'
    Assert-True -Condition (@($cleared | Where-Object { $_.Name -eq 'HTTP_PROXY' -and $_.Value -match 'procsecret' }).Count -eq 1) -Name 'cleared env list reports original value for redacted logging'
    $afterHttp = [Environment]::GetEnvironmentVariable('HTTP_PROXY', [EnvironmentVariableTarget]::Process)
    $afterHttps = [Environment]::GetEnvironmentVariable('https_proxy', [EnvironmentVariableTarget]::Process)
    Assert-True -Condition ([string]::IsNullOrEmpty($afterHttp)) -Name 'process HTTP_PROXY removed' -Detail ("after=[" + $afterHttp + "]")
    Assert-True -Condition ([string]::IsNullOrEmpty($afterHttps)) -Name 'process https_proxy removed' -Detail ("after=[" + $afterHttps + "]")
    Assert-True -Condition (-not (Test-Path -LiteralPath 'Env:HTTP_PROXY') -and -not (Test-Path -LiteralPath 'Env:https_proxy')) -Name 'cleared process proxy vars are absent from the Env provider'
    Assert-Equal -Expected $noBefore -Actual ([Environment]::GetEnvironmentVariable('NO_PROXY', [EnvironmentVariableTarget]::Process)) -Name 'NO_PROXY is not treated as a proxy variable'
} finally {
    foreach ($n in $proxyEnvNames) { [Environment]::SetEnvironmentVariable($n, $null, [EnvironmentVariableTarget]::Process) }
    foreach ($e in $savedProcessProxy) { [Environment]::SetEnvironmentVariable($e.Name, $e.Value, [EnvironmentVariableTarget]::Process) }
}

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

    $cand = @(Get-OpenCodeLocalProxyCandidates -ListeningPorts @(7890, 10810, 443, 10810, 28894, 10820))
    Assert-Equal -Expected 'http://127.0.0.1:10810|http://127.0.0.1:10820|http://127.0.0.1:7890|http://127.0.0.1:443|http://127.0.0.1:28894' -Actual ($cand -join '|') -Name 'OpenCode local proxy candidates prefer common ports and deduplicate'
    Assert-Equal -Expected 0 -Actual @(Get-OpenCodeLocalProxyCandidates -ListeningPorts @()).Count -Name 'OpenCode local proxy candidates empty without listeners'
    $wsIds = @(Get-WindscribeGuiProcessIds)
    Assert-True -Condition ($wsIds -is [array]) -Name 'Windscribe GUI detection returns an array'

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

    # Dry-run workflow passes -IgnoreSystemProxy because Windows proxy cleanup is only simulated.
    Write-OpenCodeTestService -Dir $ocDir -JsonText $staleJson
    $script:DryRun = $true
    $backupCountBefore = @(Get-ChildItem -LiteralPath $ocBackup -File -ErrorAction SilentlyContinue).Count
    $resIgn = Repair-OpenCodeProxy -Probe { $false } -IgnoreSystemProxy
    Assert-Equal -Expected 'dryrun-clear' -Actual $resIgn.Status -Name 'OpenCode dry run: IgnoreSystemProxy detects stale proxy as removable'
    Assert-Equal -Expected $true -Actual $resIgn.Changed -Name 'OpenCode dry run: IgnoreSystemProxy reports pending change'
    Assert-True -Condition ($resIgn.Message -match '40111') -Name 'OpenCode dry run: IgnoreSystemProxy message names stale port'
    Assert-Equal -Expected $staleJson -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'))) -Name 'OpenCode dry run: IgnoreSystemProxy leaves service.json unchanged'
    Assert-Equal -Expected $backupCountBefore -Actual @(Get-ChildItem -LiteralPath $ocBackup -File -ErrorAction SilentlyContinue).Count -Name 'OpenCode dry run: IgnoreSystemProxy writes no backup'
    $script:DryRun = $false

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
    Assert-Equal -Expected $true -Actual $res.FinalCheckOk -Name 'OpenCode repair: final connectivity check passes after update'
    Assert-True -Condition ($res.Message -match 'آزمایش نهایی اتصال از طریق پروکسی http://127\.0\.0\.1:10809 موفق بود') -Name 'OpenCode repair: final connectivity result reported to user'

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

    $script:DryRun = $true
    $resIgnManual = Repair-OpenCodeProxy -Probe { param($u) return ($u -eq 'http://127.0.0.1:10809') } -IgnoreSystemProxy
    Assert-Equal -Expected 'ok' -Actual $resIgnManual.Status -Name 'OpenCode dry run: IgnoreSystemProxy still keeps a reachable manual proxy'
    Assert-Equal -Expected $manualJson -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'))) -Name 'OpenCode dry run: IgnoreSystemProxy manual proxy file untouched'
    $script:DryRun = $false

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
    # Model the desktop service, the VPN control port and a changed forwarding port.
    $listeners = @{ ArmanRunning = $true; Internal = @(28894); Arman = @(10820, 28894, 32100) }
    $vpnProbe = { param($u) $u -in @('http://127.0.0.1:28894','http://127.0.0.1:32100') }
    $loopJson = $staleJson.Replace('40111','28894')
    Write-OpenCodeTestService -Dir $ocDir -JsonText $loopJson
    $failedVpn = Repair-OpenCodeProxy -Listeners $listeners -Probe { $false }
    Assert-Equal -Expected 'error' -Actual $failedVpn.Status -Name 'Arman unavailable: warn instead of clearing proxy'
    Assert-Equal -Expected $loopJson -Actual ([IO.File]::ReadAllText((Join-Path $ocDir 'service.json'))) -Name 'Failed VPN check preserves config'
    $fixedVpn = Repair-OpenCodeProxy -Listeners $listeners -Probe $vpnProbe
    Assert-Equal -Expected 'fixed' -Actual $fixedVpn.Status -Name 'Arman repair fixes self proxy'
    Assert-Equal -Expected 'http://127.0.0.1:32100' -Actual $fixedVpn.NewValue -Name 'Arman repair rejects internal and control ports'
    Assert-Equal -Expected 4 -Actual @((Get-OpenCodeProxyState).Entries | Where-Object { $_.Value -eq $fixedVpn.NewValue }).Count -Name 'Arman repair updates all four variables'
    $again = Repair-OpenCodeProxy -Listeners $listeners -Probe $vpnProbe
    Assert-Equal -Expected 'ok' -Actual $again.Status -Name 'Repeated Arman checks leave correct settings alone'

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
Assert-True -Condition ($verOut -match 'Netmend\s+2\.2\.0') -Name '-Version prints "Netmend 2.2.0"' -Detail $verOut.Trim()

if ($SkipIntegration) {
    Write-Host '  [SKIP] integration dry run (-SkipIntegration)'
} else {
    $homeDir = Join-Path $env:TEMP ('netmend-it-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    $oldHome = $env:NETMEND_HOME
    $oldOcDir = $env:NETMEND_OPENCODE_DIR
    $oldOcNoRestart = $env:NETMEND_OPENCODE_NO_RESTART
    $oldHttpProxy = [Environment]::GetEnvironmentVariable('HTTP_PROXY', [EnvironmentVariableTarget]::Process)
    $itProcProxy = 'http://ituser:itprocsecret@127.0.0.1:59999'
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
        [Environment]::SetEnvironmentVariable('HTTP_PROXY', $itProcProxy, [EnvironmentVariableTarget]::Process)
        try {
            $p = Start-Process -FilePath $psExe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $entry + '"'), '-NoGui', '-DryRun', '-NoAuto') -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
        } finally {
            [Environment]::SetEnvironmentVariable('HTTP_PROXY', $oldHttpProxy, [EnvironmentVariableTarget]::Process)
        }
        # Cache the handle before the process exits, otherwise Windows PowerShell 5.1 can report an empty ExitCode.
        $null = $p.Handle
        $p.WaitForExit()
        $exitCode = $p.ExitCode
        $p.Dispose()
        $outText = Read-SharedText $outFile
        $errText = Read-SharedText $errFile
        Remove-Item -LiteralPath $outFile, $errFile -Force -ErrorAction SilentlyContinue

        Assert-True -Condition ($exitCode -eq 0 -or $exitCode -eq 1) -Name ("dry run exits 0 or 1 (got " + $exitCode + ")") -Detail $errText.Trim()
        Assert-True -Condition ($outText -match 'SUMMARY exit=\d systemOk=(True|False) dnsOk=(True|False) directOk=(True|False) changedUser=(True|False) adminFix=(True|False) remaining=\S* opencode=\S+ proxyCleanup=(clean|fixed|needs-fix)') -Name 'dry run prints complete SUMMARY line'
        Assert-True -Condition ($outText -notmatch 'proxyCleanup=fixed') -Name 'dry run never reports proxy cleanup as applied'
        Assert-True -Condition ($outText -notmatch 'از تنظیمات ویندوز پاک شد\.') -Name 'dry run never claims old addresses were removed'
        if ($outText -match 'proxyCleanup=needs-fix') {
            Assert-True -Condition ($outText -match 'در حالت آزمایشی پاک نشد') -Name 'dry run proxyCleanup=needs-fix uses honest dry-run wording'
        }
        Assert-True -Condition ($outText -match 'پروکسی محیطیِ این اجرا') -Name 'dry run reports ignored inherited process proxy'
        Assert-True -Condition ($outText -match '\*\*\*@127\.0\.0\.1:59999' -and $outText -notmatch 'itprocsecret') -Name 'dry run masks credentials of inherited process proxy'
        $logDir = Join-Path $homeDir 'logs'
        $logs = @(Get-ChildItem -LiteralPath $logDir -Filter 'run-*.log' -ErrorAction SilentlyContinue)
        Assert-True -Condition ($logs.Count -ge 1) -Name 'dry run writes a run log under NETMEND_HOME\logs'
        if ($logs.Count -ge 1) {
            $logText = [IO.File]::ReadAllText($logs[0].FullName, [Text.Encoding]::UTF8)
            Assert-True -Condition ($logText -match 'RUN START' -and $logText -match 'RUN END') -Name 'run log contains RUN START and RUN END'
            Assert-True -Condition ($logText -match 'DryRun') -Name 'run log records DryRun mode'
            Assert-True -Condition ($logText -match 'OpenCode dry-run') -Name 'dry run logs the stale OpenCode proxy it would fix'
            Assert-True -Condition ($logText -notmatch 'it-password') -Name 'run log never contains the OpenCode service password'
            Assert-True -Condition ($logText -notmatch 'itprocsecret') -Name 'run log never contains inherited proxy credentials'
            Assert-True -Condition ($logText -match 'Ignored inherited process proxy env HTTP_PROXY=') -Name 'run log records ignored inherited process proxy'
            Assert-True -Condition ($logText -notmatch 'removed from Windows settings') -Name 'dry-run log never claims Windows proxy removal'
        }
        Assert-Equal -Expected $itOcStale -Actual ([IO.File]::ReadAllText($itOcSvc, [Text.Encoding]::UTF8)) -Name 'dry run leaves the OpenCode service.json untouched'
        Assert-True -Condition ($errText.Trim().Length -eq 0) -Name 'dry run writes nothing to stderr' -Detail $errText.Trim()
    } finally {
        [Environment]::SetEnvironmentVariable('HTTP_PROXY', $oldHttpProxy, [EnvironmentVariableTarget]::Process)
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
