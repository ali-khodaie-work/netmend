# OpenCode integration: align the proxy settings persisted for OpenCode's background service
# with the connection that actually works right now. Stale proxy variables that point at a dead
# local port (for example http://127.0.0.1:40111) are removed so OpenCode connects directly, or
# replaced with the currently working system proxy.
#
# Only proxy environment variables inside %USERPROFILE%\.config\opencode\service.json are touched.
# The service password, model/provider settings and every other environment variable are preserved,
# and a backup of the original file is written before any change.

$script:OpenCodeProxyNamePattern = '(?i)^(http|https|all|ftp)_proxy$'
$script:OpenCodeCommonProxyPorts = @(10810, 10809, 10808, 10811, 10820, 10830, 7890, 7891, 7897, 8080, 8118, 8888, 1080, 2080, 20171, 20172, 20808, 20809)

function Get-OpenCodeConfigDir {
    if (-not [string]::IsNullOrWhiteSpace($env:NETMEND_OPENCODE_DIR)) { return [string]$env:NETMEND_OPENCODE_DIR }
    if (-not [string]::IsNullOrWhiteSpace($env:OPENCODE_CONFIG_DIR)) { return [string]$env:OPENCODE_CONFIG_DIR }
    $xdg = $env:XDG_CONFIG_HOME
    if (-not [string]::IsNullOrWhiteSpace($xdg)) { return (Join-Path $xdg 'opencode') }
    return (Join-Path $env:USERPROFILE '.config\opencode')
}

function ConvertTo-OpenCodeProxyUrl {
    # Accepts values such as "http://127.0.0.1:40111", "127.0.0.1:10809" or "socks5://127.0.0.1:1080".
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $raw = $Value.Trim()
    $candidate = $raw
    if ($candidate -notmatch '^[A-Za-z][A-Za-z0-9+.-]*://') { $candidate = 'http://' + $candidate }
    try { $uri = [Uri]$candidate } catch { return $null }
    if (-not $uri.Host -or $uri.Port -le 0) { return $null }
    $scheme = $uri.Scheme.ToLowerInvariant()
    if (@('http', 'https', 'socks', 'socks4', 'socks5', 'socks5h') -notcontains $scheme) { return $null }
    $hostPart = $uri.DnsSafeHost.ToLowerInvariant()
    if ($hostPart.Contains(':')) { $hostPart = '[' + $hostPart + ']' }
    return [PSCustomObject]@{
        Raw            = $raw
        Url            = $candidate
        Normalized     = ('{0}://{1}:{2}' -f $scheme, $hostPart, $uri.Port)
        Scheme         = $scheme
        Host           = $uri.DnsSafeHost
        Port           = $uri.Port
        HasCredentials = (-not [string]::IsNullOrEmpty($uri.UserInfo))
    }
}

function Protect-OpenCodeProxyLog {
    # Hide URL credentials before a proxy value is written to logs or reports.
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    return (Protect-ProxyCredentials -Text $Text)
}

function Initialize-OpenCodeJson {
    # The helper handles service.json files that contain keys differing only by case (NO_PROXY and
    # no_proxy), which Windows PowerShell 5.1's ConvertFrom-Json refuses to load.
    if ('Netmend.OpenCodeJson' -as [type]) { return }
    $csPath = Join-Path $PSScriptRoot 'OpenCodeJson.cs'
    if (-not (Test-Path -LiteralPath $csPath -PathType Leaf)) { throw ('OpenCodeJson.cs not found: ' + $csPath) }
    Add-Type -Path $csPath -ErrorAction Stop
}

function Get-OpenCodeProxyEntries {
    param($EnvObject)
    $list = New-Object System.Collections.Generic.List[object]
    if ($null -eq $EnvObject) { return $list }
    if ($EnvObject -isnot [Netmend.JsonObject]) { return $list }
    foreach ($p in @($EnvObject.Pairs)) {
        if ($p.Key -match $script:OpenCodeProxyNamePattern -and $p.Value -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$p.Value)) {
            $list.Add([PSCustomObject]@{ Name = $p.Key; Value = [string]$p.Value }) | Out-Null
        }
    }
    return $list
}

function Get-OpenCodeProxyState {
    param([string]$ConfigDir = '')
    $dir = if (-not [string]::IsNullOrWhiteSpace($ConfigDir)) { $ConfigDir } else { Get-OpenCodeConfigDir }
    $svcPath = Join-Path $dir 'service.json'
    $state = [PSCustomObject]@{
        Found       = $false
        ConfigDir   = $dir
        ServicePath = $svcPath
        Exists      = $false
        ParseOk     = $false
        Root        = $null
        EnvPair     = $null
        Entries     = @()
        Error       = ''
    }
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return $state }
    $state.Found = $true
    if (-not (Test-Path -LiteralPath $svcPath -PathType Leaf)) { return $state }
    $state.Exists = $true
    try {
        $raw = [IO.File]::ReadAllText($svcPath, [Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($raw)) { throw 'service.json is empty' }
        Initialize-OpenCodeJson
        $root = [Netmend.OpenCodeJson]::Parse($raw)
        if (-not ($root -is [Netmend.JsonObject])) { throw 'service.json must contain a JSON object' }
        $envPair = $root.Find('env', $true)
        $envObj = $null
        if ($null -ne $envPair) {
            if (-not ($envPair.Value -is [Netmend.JsonObject])) { throw 'env in service.json is not a JSON object' }
            $envObj = $envPair.Value
        }
        $state.Root = $root
        $state.EnvPair = $envPair
        $state.Entries = @(Get-OpenCodeProxyEntries -EnvObject $envObj)
        $state.ParseOk = $true
    } catch {
        $state.Error = $_.Exception.Message
    }
    return $state
}

function Test-OpenCodeProxyProbe {
    # Sends a tiny HTTP request through the proxy. Only a proxy that really forwards traffic counts as
    # working; a local port that merely accepts connections (or demands credentials) is not enough.
    param(
        [string]$ProxyUrl,
        [int]$TimeoutMs = 2500,
        [string]$TestUrl = 'http://www.msftconnecttest.com/connecttest.txt'
    )
    $info = ConvertTo-OpenCodeProxyUrl -Value $ProxyUrl
    if (-not $info) { return $false }
    if (@('http', 'https') -notcontains $info.Scheme) {
        return (Test-TcpPort -HostName $info.Host -Port $info.Port -TimeoutMs ([Math]::Min($TimeoutMs, 700)))
    }
    $response = $null
    try {
        $request = [System.Net.HttpWebRequest]::Create($TestUrl)
        $request.Proxy = New-Object System.Net.WebProxy($info.Url)
        $request.Timeout = $TimeoutMs
        $request.ReadWriteTimeout = $TimeoutMs
        $request.KeepAlive = $false
        $request.AllowAutoRedirect = $false
        $request.UserAgent = 'Netmend'
        $response = $request.GetResponse()
        $code = [int]$response.StatusCode
        return ($code -eq 200)
    } catch {
        return $false
    } finally {
        if ($response) { try { $response.Close() } catch { } }
    }
}

function Get-OpenCodeLocalProxyCandidates {
    # Pure ordering helper: common local proxy ports first (V2RayN, Arman, Clash, ...), then any
    # other listening loopback port. Only ports that are actually listening are returned.
    param([int[]]$ListeningPorts = @())
    $common = $script:OpenCodeCommonProxyPorts
    $set = New-Object 'System.Collections.Generic.HashSet[int]'
    foreach ($p in @($ListeningPorts)) { if ($p -gt 0 -and $p -le 65535) { [void]$set.Add([int]$p) } }
    $urls = New-Object System.Collections.Generic.List[string]
    foreach ($p in $common) {
        if ($set.Contains($p)) { $u = 'http://127.0.0.1:{0}' -f $p; if (-not $urls.Contains($u)) { $urls.Add($u) } }
    }
    foreach ($p in @($set | Sort-Object)) {
        $u = 'http://127.0.0.1:{0}' -f $p
        if (-not $urls.Contains($u)) { $urls.Add($u) }
    }
    return @($urls)
}

function Get-OpenCodeActiveProxy {
    # Finds the proxy the user is connected through right now: the Windows system proxy (WinINET),
    # the WinHTTP proxy, proxy variables inherited from the shell, or a healthy local proxy
    # listening on loopback (for example 127.0.0.1:10810 while a VPN client is connected).
    # A candidate is only accepted when the probe confirms it forwards traffic.
    param([scriptblock]$Probe = $null, [int[]]$ListeningPorts = $null)
    $probeFn = {
        param([string]$Url)
        if ($Probe) { return [bool](& $Probe $Url) }
        return [bool](Test-OpenCodeProxyProbe -ProxyUrl $Url)
    }

    $tryEndpoints = {
        param([string]$ProxyString)
        $eps = @(Get-ProxyEndpoints -ProxyString $ProxyString)
        # Prefer an explicitly https-qualified endpoint, then http, then anything else.
        $ordered = @($eps | Where-Object { $_.Scheme -ieq 'https' }) + @($eps | Where-Object { $_.Scheme -ieq 'http' }) + @($eps | Where-Object { $_.Scheme -notin @('https', 'http') })
        foreach ($ep in $ordered) {
            if (-not $ep.Host -or $ep.Port -le 0) { continue }
            $scheme = 'http'
            if ($ep.Scheme) {
                $scheme = $ep.Scheme.ToLowerInvariant()
                if ($scheme -eq 'socks') { $scheme = 'socks5' }
            }
            $url = '{0}://{1}:{2}' -f $scheme, $ep.Host, $ep.Port
            $info = ConvertTo-OpenCodeProxyUrl -Value $url
            if (-not $info) { continue }
            if (& $probeFn $info.Url) { return $info }
        }
        return $null
    }

    $userProxy = Get-ProxySettings -Scope 'User'
    if ($userProxy.ProxyEnable -eq 1 -and -not [string]::IsNullOrWhiteSpace($userProxy.ProxyServer)) {
        $found = & $tryEndpoints $userProxy.ProxyServer
        if ($found) { return $found }
    }

    $winhttp = Get-WinHttpProxyState
    if ($winhttp.Ok -and -not $winhttp.IsDirect -and -not [string]::IsNullOrWhiteSpace($winhttp.ProxyString)) {
        $found = & $tryEndpoints $winhttp.ProxyString
        if ($found) { return $found }
    }

    foreach ($name in @('HTTPS_PROXY', 'https_proxy', 'HTTP_PROXY', 'http_proxy', 'ALL_PROXY', 'all_proxy')) {
        $val = [Environment]::GetEnvironmentVariable($name)
        if ([string]::IsNullOrWhiteSpace($val)) { continue }
        $info = ConvertTo-OpenCodeProxyUrl -Value $val
        if ($info -and (& $probeFn $info.Url)) { return $info }
    }

    $ports = $ListeningPorts
    if ($null -eq $ports) {
        # Probe known proxy ports on any interface, plus other listeners bound specifically to
        # loopback. Skipping unrelated system listeners keeps a run fast when no proxy is running.
        $picked = New-Object 'System.Collections.Generic.HashSet[int]'
        try {
            foreach ($ep in @([System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners())) {
                $p = [int]$ep.Port
                if ($p -le 0 -or $p -gt 65535) { continue }
                if ($script:OpenCodeCommonProxyPorts -contains $p -or [System.Net.IPAddress]::IsLoopback($ep.Address)) { [void]$picked.Add($p) }
            }
        } catch { }
        $ports = @($picked)
    }
    foreach ($url in @(Get-OpenCodeLocalProxyCandidates -ListeningPorts $ports)) {
        $info = ConvertTo-OpenCodeProxyUrl -Value $url
        if ($info -and (& $probeFn $info.Url)) { return $info }
    }
    return $null
}

function Test-OpenCodeServiceRunning {
    try {
        $procs = @(Get-CimInstance Win32_Process -Filter "Name='opencode-cli.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match '(?i)(^|\s)--service(\s|$)' })
        return ($procs.Count -gt 0)
    } catch {
        return $false
    }
}

function Find-OpenCodeCli {
    $candidates = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='opencode-cli.exe'" -ErrorAction SilentlyContinue)) {
            if (-not $p.ExecutablePath) { continue }
            if ([string]$p.CommandLine -match '(?i)(^|\s)--service(\s|$)') {
                $candidates.Insert(0, [string]$p.ExecutablePath)
            } else {
                $candidates.Add([string]$p.ExecutablePath)
            }
        }
    } catch { }
    $runeCliDir = Join-Path $env:APPDATA 'rune-opencode.stable\cli'
    if (Test-Path -LiteralPath $runeCliDir -PathType Container) {
        try {
            foreach ($f in @(Get-ChildItem -LiteralPath $runeCliDir -Recurse -Filter 'opencode-cli.exe' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3)) {
                $candidates.Add($f.FullName)
            }
        } catch { }
    }
    $candidates.Add((Join-Path $env:LOCALAPPDATA 'Programs\ai.opencode.desktop\opencode-cli.exe'))
    $candidates.Add((Join-Path $env:LOCALAPPDATA 'Programs\opencode\opencode-cli.exe'))
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c -PathType Leaf)) { return $c }
    }
    return $null
}

function Restart-OpenCodeServiceIfRunning {
    if (-not (Test-OpenCodeServiceRunning)) {
        return 'سرویس OpenCode در حال اجرا نبود؛ تنظیمات جدید در اجرای بعدی OpenCode اعمال می‌شود.'
    }
    $cli = Find-OpenCodeCli
    if (-not $cli) {
        return 'برای اعمال فوری، OpenCode را یک‌بار ببندید و دوباره باز کنید.'
    }
    try {
        $res = Invoke-CapturedProcess -FilePath $cli -Arguments 'service restart' -TimeoutMs 15000
        if ($res.TimedOut) {
            return 'راه‌اندازی مجدد سرویس OpenCode طول کشید؛ اگر OpenCode باز نمی‌شود آن را یک‌بار ببندید و دوباره باز کنید.'
        }
        if ([int]$res.ExitCode -eq 0) {
            return 'سرویس OpenCode با تنظیمات جدید راه‌اندازی مجدد شد.'
        }
        return 'راه‌اندازی مجدد خودکار سرویس OpenCode انجام نشد؛ OpenCode را یک‌بار ببندید و دوباره باز کنید.'
    } catch {
        return 'راه‌اندازی مجدد خودکار سرویس OpenCode انجام نشد؛ OpenCode را یک‌بار ببندید و دوباره باز کنید.'
    }
}

# Only consider listeners owned by the VPN core. OpenCode's own HTTP server can
# answer an ordinary GET, but it must never become its own upstream proxy.
function Get-OpenCodeListenerState {
    $vpn = @(Get-Process -Name 'arman-vpn-core' -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    $cli = @(Get-Process -Name 'opencode-cli','opencode-desktop' -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    $ports = @{ ArmanRunning = ($vpn.Count -gt 0); Arman = @(); Internal = @() }
    if ($vpn.Count + $cli.Count -gt 0) {
        try {
            $listeners = Get-NetTCPConnection -State Listen -ErrorAction Stop
            foreach ($l in $listeners) {
                if ($cli -contains $l.OwningProcess) { $ports.Internal += $l.LocalPort }
                if ($vpn -contains $l.OwningProcess -and $l.LocalAddress -in @('127.0.0.1','0.0.0.0')) {
                    $ports.Arman += $l.LocalPort
                }
            }
        } catch { Write-Log 'OpenCode: could not enumerate local listeners' 'WARN' }
    }
    return $ports
}

function Repair-OpenCodeProxy {
    param(
        [string]$ConfigDir = '',
        [string]$ActiveProxyUrl = '',
        [scriptblock]$Probe = $null,
        [switch]$NoServiceRestart,
        [switch]$IgnoreSystemProxy,
        $Listeners = $null
    )
    $dry = [bool]$script:DryRun
    $result = [PSCustomObject]@{
        Status       = 'clean'
        Changed      = $false
        Message      = ''
        OldValues    = @()
        NewValue     = ''
        BackupPath   = ''
        ServiceNote  = ''
        FinalCheckOk = $null
    }
    $state = Get-OpenCodeProxyState -ConfigDir $ConfigDir
    if (-not $state.Found) {
        $result.Status = 'notfound'
        $result.Message = 'OpenCode روی این سیستم پیدا نشد؛ تنظیمات پروکسی آن بررسی نشد.'
        Write-Log ("OpenCode: config directory not found ({0})" -f $state.ConfigDir)
        return $result
    }
    if (-not $state.Exists) {
        $result.Status = 'noconfig'
        $result.Message = 'OpenCode نصب است ولی فایل تنظیمات سرویس (service.json) ندارد؛ پروکسی ذخیره‌شده‌ای برای اصلاح پیدا نشد.'
        Write-Log ("OpenCode: service.json not found in {0}" -f $state.ConfigDir)
        return $result
    }
    if (-not $state.ParseOk) {
        $result.Status = 'error'
        $result.Message = 'تنظیمات OpenCode خوانده نشد و تغییری هم داده نشد: ' + $state.Error
        Write-Log ("OpenCode: service.json parse failed: " + $state.Error) 'WARN'
        return $result
    }
    $entries = @($state.Entries)
    if ($entries.Count -eq 0) {
        $result.Status = 'clean'
        $result.Message = 'OpenCode پروکسی ذخیره‌شده‌ای ندارد؛ اتصال آن مستقیم است و نیازی به تغییر نیست.'
        Write-Log 'OpenCode: no persisted proxy variables in service.json'
        return $result
    }

    $oldUnique = @($entries | ForEach-Object { $_.Value } | Select-Object -Unique)
    $oldDisplay = (@($oldUnique | ForEach-Object { Protect-OpenCodeProxyLog $_ }) -join '، ')
    $result.OldValues = $oldUnique

    $rootObj = $state.Root
    $envPair = $state.EnvPair
    $envObj = $null
    if ($null -ne $envPair) { $envObj = $envPair.Value }
    # Snapshots used to prove the rewrite changed nothing except the proxy variables.
    $envPairBase = $null
    if ($null -ne $envPair) { $envPairBase = $envPair.PSObject.BaseObject }
    $origTopOther = New-Object System.Collections.Generic.List[string]
    foreach ($p in @($rootObj.Pairs)) {
        if ($null -ne $envPairBase -and [object]::ReferenceEquals($p.PSObject.BaseObject, $envPairBase)) { continue }
        $origTopOther.Add(('{0}={1}' -f $p.Key, [Netmend.OpenCodeJson]::SerializeValue($p.Value))) | Out-Null
    }
    $origEnvOther = New-Object System.Collections.Generic.List[string]
    $origProxyPairCount = 0
    if ($null -ne $envObj) {
        foreach ($p in @($envObj.Pairs)) {
            if ($p.Key -match $script:OpenCodeProxyNamePattern) {
                $origProxyPairCount++
                continue
            }
            $origEnvOther.Add(('{0}={1}' -f $p.Key, [Netmend.OpenCodeJson]::SerializeValue($p.Value))) | Out-Null
        }
    }

    # Decide whether OpenCode should use the currently working proxy or connect directly.
    $activeInfo = $null
    $checkDirect = -not $Probe
    if (-not $Probe -and -not $Listeners) { $Listeners = Get-OpenCodeListenerState }
    if ($Listeners) {
        $useArman = $Listeners.ArmanRunning
        $internalPorts = $Listeners.Internal
        $customProbe = $Probe
        $Probe = {
            param($proxyAddress)
            $endpoint = ConvertTo-OpenCodeProxyUrl -Value $proxyAddress
            if (-not $endpoint) { return $false }
            if ($endpoint.Host -in @('127.0.0.1','localhost','::1','0.0.0.0') -and $internalPorts -contains $endpoint.Port) { return $false }
            if ($customProbe) { return (& $customProbe $proxyAddress) }
            if (-not $useArman) { return (Test-OpenCodeProxyProbe -ProxyUrl $proxyAddress) }
            return (Test-OpenCodeProxyProbe -ProxyUrl $proxyAddress -TimeoutMs 4500 -TestUrl 'https://opencode.ai/zen/v1/models')
        }
    }
    if ($Listeners -and $Listeners.ArmanRunning -and -not $ActiveProxyUrl) {
        foreach ($url in @(Get-OpenCodeLocalProxyCandidates -ListeningPorts $Listeners.Arman)) {
            if (& $Probe $url) {
                $activeInfo = ConvertTo-OpenCodeProxyUrl -Value $url
                break
            }
        }
        if (-not $activeInfo) {
            $result.Status = 'error'
            $result.Message = 'اتصال آرمان به OpenCode تأیید نشد. تنظیمات قبلی حفظ شد. پس از اتصال VPN دوباره بررسی کنید.'
            Write-Log 'OpenCode: no verified Arman HTTPS proxy. Configuration preserved.' 'WARN'
            return $result
        }
    } elseif (-not [string]::IsNullOrWhiteSpace($ActiveProxyUrl)) {
        $candidate = ConvertTo-OpenCodeProxyUrl -Value $ActiveProxyUrl
        if ($candidate) {
            $ok = $false
            if ($Probe) { $ok = [bool](& $Probe $candidate.Url) } else { $ok = Test-OpenCodeProxyProbe -ProxyUrl $candidate.Url }
            if ($ok) { $activeInfo = $candidate }
        }
    } elseif ($IgnoreSystemProxy) {
        # Used by -DryRun: Windows proxy cleanup is only simulated in dry-run, so OpenCode must
        # evaluate the settings that will exist after the real cleanup (no Windows proxy).
        $activeInfo = $null
    } else {
        $activeInfo = Get-OpenCodeActiveProxy -Probe $Probe
    }

    $action = ''
    if ($activeInfo) {
        $allMatch = $true
        foreach ($e in $entries) {
            $parsed = ConvertTo-OpenCodeProxyUrl -Value $e.Value
            if (-not $parsed -or $parsed.Normalized -ne $activeInfo.Normalized) { $allMatch = $false; break }
        }
        if ($allMatch) {
            $result.Status = 'ok'
            $result.Message = ('OpenCode از پروکسی فعال {0} استفاده می‌کند؛ تغییری لازم نیست.' -f (Protect-OpenCodeProxyLog $activeInfo.Url))
            Write-Log ('OpenCode: persisted proxy already matches the active proxy {0}' -f (Protect-OpenCodeProxyLog $activeInfo.Url))
            return $result
        }
        $action = 'update'
        $result.NewValue = $activeInfo.Url
    } else {
        # No active system proxy: keep a manually configured proxy that still works, otherwise drop stale entries.
        $anyDead = $false
        foreach ($v in $oldUnique) {
            $ok = $false
            $info = ConvertTo-OpenCodeProxyUrl -Value $v
            if ($info) {
                if ($Probe) { $ok = [bool](& $Probe $info.Url) } else { $ok = Test-OpenCodeProxyProbe -ProxyUrl $info.Url }
            }
            if (-not $ok) { $anyDead = $true; break }
        }
        if (-not $anyDead) {
            $result.Status = 'ok'
            $result.Message = ('پروکسی ذخیره‌شدهٔ OpenCode ({0}) در دسترس است؛ تغییری لازم نیست.' -f $oldDisplay)
            Write-Log 'OpenCode: persisted proxy forwards traffic; keeping it'
            return $result
        }
        $action = 'clear'
    }

    if ($dry) {
        $result.Changed = $true
        if ($action -eq 'update') {
            $result.Status = 'dryrun-update'
            $result.Message = ('حالت آزمایشی: پروکسی OpenCode از {0} به پروکسی فعال {1} تغییر می‌کند.' -f $oldDisplay, (Protect-OpenCodeProxyLog $activeInfo.Url))
            Write-Log ('OpenCode dry-run: would update proxy from {0} to {1}' -f $oldDisplay, (Protect-OpenCodeProxyLog $activeInfo.Url))
        } else {
            $result.Status = 'dryrun-clear'
            $result.Message = ('حالت آزمایشی: پروکسی ذخیره‌شدهٔ OpenCode ({0}) در دسترس نیست و حذف می‌شود تا OpenCode مستقیم وصل شود.' -f $oldDisplay)
            Write-Log ('OpenCode dry-run: would remove unreachable proxy {0}' -f $oldDisplay)
        }
        return $result
    }

    # Back up the live service.json before touching it.
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $backupPath = Join-Path $script:BackupDir ('opencode-service-{0}.json' -f $stamp)
    try {
        if (-not (Test-Path -LiteralPath $script:BackupDir)) { New-Item -ItemType Directory -Path $script:BackupDir -Force | Out-Null }
        Copy-Item -LiteralPath $state.ServicePath -Destination $backupPath -Force -ErrorAction Stop
        if (-not (Test-Path -LiteralPath $backupPath -PathType Leaf)) { throw 'backup file was not created' }
    } catch {
        $result.Status = 'error'
        $result.Message = 'تهیهٔ نسخهٔ پشتیبان از تنظیمات OpenCode ناموفق بود؛ هیچ تغییری اعمال نشد: ' + $_.Exception.Message
        Write-Log ('OpenCode: backup failed; aborting: ' + $_.Exception.Message) 'WARN'
        return $result
    }
    $result.BackupPath = $backupPath

    if ($action -eq 'update') {
        foreach ($p in @($envObj.Pairs)) {
            if ($p.Key -match $script:OpenCodeProxyNamePattern) { $p.Value = [string]$activeInfo.Url }
        }
    } else {
        for ($i = $envObj.Pairs.Count - 1; $i -ge 0; $i--) {
            if ($envObj.Pairs[$i].Key -match $script:OpenCodeProxyNamePattern) { $envObj.Pairs.RemoveAt($i) }
        }
    }

    $json = [Netmend.OpenCodeJson]::Serialize($rootObj)
    $tmpPath = $state.ServicePath + '.netmend.tmp'
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    try {
        [IO.File]::WriteAllText($tmpPath, $json, $utf8NoBom)
        # Validate the serialized file before it replaces the live configuration: it must parse as a
        # JSON object, keep every unrelated field and environment variable byte-for-byte equivalent,
        # and contain exactly the intended proxy variables.
        $verify = [Netmend.OpenCodeJson]::Parse([IO.File]::ReadAllText($tmpPath, [Text.Encoding]::UTF8))
        if (-not ($verify -is [Netmend.JsonObject])) { throw 'serialized config is not a JSON object' }
        $vEnvPair = $verify.Find('env', $true)
        $vEnvObj = $null
        if ($null -ne $vEnvPair) {
            if (-not ($vEnvPair.Value -is [Netmend.JsonObject])) { throw 'serialized env is not a JSON object' }
            $vEnvObj = $vEnvPair.Value
        }
        $vEnvPairBase = $null
        if ($null -ne $vEnvPair) { $vEnvPairBase = $vEnvPair.PSObject.BaseObject }
        $vTopOther = New-Object System.Collections.Generic.List[string]
        foreach ($p in @($verify.Pairs)) {
            if ($null -ne $vEnvPairBase -and [object]::ReferenceEquals($p.PSObject.BaseObject, $vEnvPairBase)) { continue }
            $vTopOther.Add(('{0}={1}' -f $p.Key, [Netmend.OpenCodeJson]::SerializeValue($p.Value))) | Out-Null
        }
        if ((@($origTopOther) -join "`n") -ne (@($vTopOther) -join "`n")) { throw 'unrelated top-level fields changed during serialization' }
        $vEnvOther = New-Object System.Collections.Generic.List[string]
        $vProxyPairCount = 0
        if ($null -ne $vEnvObj) {
            foreach ($p in @($vEnvObj.Pairs)) {
                if ($p.Key -match $script:OpenCodeProxyNamePattern) {
                    $vProxyPairCount++
                    continue
                }
                $vEnvOther.Add(('{0}={1}' -f $p.Key, [Netmend.OpenCodeJson]::SerializeValue($p.Value))) | Out-Null
            }
        }
        if ((@($origEnvOther) -join "`n") -ne (@($vEnvOther) -join "`n")) { throw 'unrelated environment variables changed during serialization' }
        $vEntries = @(Get-OpenCodeProxyEntries -EnvObject $vEnvObj)
        if ($action -eq 'clear') {
            if ($vProxyPairCount -gt 0 -or $vEntries.Count -gt 0) { throw 'proxy variables were not removed' }
        }
        if ($action -eq 'update') {
            if ($vEntries.Count -eq 0 -or $vProxyPairCount -ne $origProxyPairCount -or $vEntries.Count -ne $origProxyPairCount) { throw 'proxy variables disappeared while updating' }
            foreach ($e in $vEntries) {
                $pi = ConvertTo-OpenCodeProxyUrl -Value $e.Value
                if (-not $pi -or $pi.Normalized -ne $activeInfo.Normalized) { throw 'proxy variables were not updated' }
            }
        }
        Move-Item -LiteralPath $tmpPath -Destination $state.ServicePath -Force -ErrorAction Stop
    } catch {
        if (Test-Path -LiteralPath $tmpPath) { Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue }
        $result.Status = 'error'
        $result.Message = 'نوشتن تنظیمات OpenCode ناموفق بود و نسخهٔ قبلی حفظ شد: ' + $_.Exception.Message
        Write-Log ('OpenCode: write/verify failed: ' + $_.Exception.Message) 'WARN'
        return $result
    }

    $result.Changed = $true
    $result.Status = 'fixed'
    if ($action -eq 'update') {
        $result.Message = ('پروکسی OpenCode از {0} به پروکسی فعال {1} به‌روزرسانی شد.' -f $oldDisplay, (Protect-OpenCodeProxyLog $activeInfo.Url))
    } else {
        $result.Message = ('پروکسی جاماندهٔ OpenCode ({0}) حذف شد و اتصال مستقیم برای آن تنظیم شد.' -f $oldDisplay)
    }
    $newLogValue = ''
    if ($action -eq 'update') { $newLogValue = Protect-OpenCodeProxyLog $activeInfo.Url }
    Write-Log ('OpenCode: {0} proxy env in service.json (old={1} new={2}) backup={3}' -f $action, $oldDisplay, $newLogValue, $backupPath)

    if (-not $NoServiceRestart -and [string]::IsNullOrWhiteSpace([string]$env:NETMEND_OPENCODE_NO_RESTART)) {
        $note = Restart-OpenCodeServiceIfRunning
        $result.ServiceNote = $note
        if ($note) {
            $result.Message = $result.Message + ' ' + $note
            Write-Log ('OpenCode service: ' + $note)
        }
    } else {
        Write-Log 'OpenCode service restart skipped for this run'
    }

    # Final connectivity check through the proxy that is now persisted for OpenCode.
    if ($action -eq 'update') {
        $finalOk = $false
        if ($Probe) { $finalOk = [bool](& $Probe $activeInfo.Url) } else { $finalOk = [bool](Test-OpenCodeProxyProbe -ProxyUrl $activeInfo.Url) }
        $result.FinalCheckOk = $finalOk
        $safeFinal = Protect-OpenCodeProxyLog $activeInfo.Url
        if ($finalOk) {
            $result.Message = $result.Message + (' آزمایش نهایی اتصال از طریق پروکسی {0} موفق بود.' -f $safeFinal)
            Write-Log ('OpenCode final connectivity check via {0}: ok' -f $safeFinal)
        } else {
            $result.Message = $result.Message + (' آزمایش نهایی اتصال از طریق پروکسی {0} ناموفق بود؛ اتصال شبکه یا VPN را بررسی کنید.' -f $safeFinal)
            Write-Log ('OpenCode final connectivity check via {0}: failed' -f $safeFinal) 'WARN'
        }
    } elseif ($checkDirect) {
        $directOk = [bool](Test-DirectInternet)
        $result.FinalCheckOk = $directOk
        if ($directOk) {
            $result.Message = $result.Message + ' آزمایش نهایی اتصال مستقیم موفق بود.'
            Write-Log 'OpenCode final direct connectivity check: ok'
        } else {
            $result.Message = $result.Message + ' آزمایش نهایی اتصال مستقیم ناموفق بود؛ اتصال شبکه یا VPN را بررسی کنید.'
            Write-Log 'OpenCode final direct connectivity check: failed' 'WARN'
        }
    }
    return $result
}
