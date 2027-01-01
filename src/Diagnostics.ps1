# Diagnostics: connectivity tests, VPN/proxy state detection, admin task selection

# Expensive read-only probes (Windscribe CLI, orphan-TUN CIM queries) are cached for the duration
# of one workflow pass and invalidated after any admin batch so a run stays fast without stale data.
$script:DiagCache = @{}

function Reset-DiagnosticsCache {
    $script:DiagCache = @{}
}

function Invoke-CapturedProcess {
    param([string]$FilePath, [string]$Arguments = '', [int]$TimeoutMs = 6000)
    $result = [PSCustomObject]@{ Started = $false; TimedOut = $false; ExitCode = -1; StdOut = ''; StdErr = '' }
    $proc = $null
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FilePath
        $psi.Arguments = $Arguments
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $proc = New-Object System.Diagnostics.Process
        $proc.StartInfo = $psi
        if (-not $proc.Start()) { return $result }
        $result.Started = $true
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit($TimeoutMs)) {
            $result.TimedOut = $true
            try { $proc.Kill() } catch { }
            try { [void]$proc.WaitForExit(1000) } catch { }
        } else {
            try { $proc.WaitForExit() } catch { }
        }
        try { $result.ExitCode = $proc.ExitCode } catch { }
        try { if ($outTask.IsCompleted) { $result.StdOut = [string]$outTask.Result } } catch { }
        try { if ($errTask.IsCompleted) { $result.StdErr = [string]$errTask.Result } } catch { }
    } catch {
    } finally {
        if ($proc) { try { $proc.Dispose() } catch { } }
    }
    return $result
}

function Test-DirectInternet {
    Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue
    $targets = @(
        'http://www.msftconnecttest.com/connecttest.txt',
        'https://www.cloudflare.com/cdn-cgi/trace',
        'https://chatgpt.com/cdn-cgi/trace'
    )
    foreach ($url in $targets) {
        $handler = $null; $client = $null
        $sw = [Diagnostics.Stopwatch]::StartNew()
        try {
            $handler = New-Object System.Net.Http.HttpClientHandler
            $handler.UseProxy = $false
            $client = New-Object System.Net.Http.HttpClient($handler)
            $client.Timeout = [TimeSpan]::FromSeconds(5)
            $resp = $client.GetAsync($url).GetAwaiter().GetResult()
            $code = [int]$resp.StatusCode
            try { $resp.Dispose() } catch { }
            if ($code -ge 200 -and $code -lt 400) {
                Write-Log ("Direct internet test OK: {0} -> HTTP {1} in {2} ms" -f $url, $code, [int]$sw.ElapsedMilliseconds)
                return [PSCustomObject]@{ Ok = $true; Url = $url; Code = $code; Ms = [int]$sw.ElapsedMilliseconds }
            }
            Write-Log ("Direct internet test {0} returned HTTP {1}" -f $url, $code)
        } catch {
            Write-Log ("Direct internet test {0} failed: {1}" -f $url, $_.Exception.GetBaseException().Message)
        } finally {
            try { if ($client) { $client.Dispose() } } catch { }
            try { if ($handler) { $handler.Dispose() } } catch { }
        }
    }
    return [PSCustomObject]@{ Ok = $false; Url = ''; Code = 0; Ms = 0 }
}

function Test-SystemInternet {
    # Uses the normal Windows/.NET system proxy path, i.e. what ordinary apps experience.
    Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue
    $targets = @(
        'https://www.cloudflare.com/cdn-cgi/trace',
        'https://chatgpt.com/cdn-cgi/trace',
        'http://www.msftconnecttest.com/connecttest.txt'
    )
    foreach ($url in $targets) {
        $handler = $null; $client = $null
        $sw = [Diagnostics.Stopwatch]::StartNew()
        try {
            $handler = New-Object System.Net.Http.HttpClientHandler
            $handler.UseProxy = $true
            $client = New-Object System.Net.Http.HttpClient($handler)
            $client.Timeout = [TimeSpan]::FromSeconds(5)
            $resp = $client.GetAsync($url).GetAwaiter().GetResult()
            $code = [int]$resp.StatusCode
            try { $resp.Dispose() } catch { }
            if ($code -ge 200 -and $code -lt 400) {
                Write-Log ("System-path internet test OK: {0} -> HTTP {1} in {2} ms" -f $url, $code, [int]$sw.ElapsedMilliseconds)
                return [PSCustomObject]@{ Ok = $true; Url = $url; Code = $code; Ms = [int]$sw.ElapsedMilliseconds }
            }
            Write-Log ("System-path internet test {0} returned HTTP {1}" -f $url, $code)
        } catch {
            Write-Log ("System-path internet test {0} failed: {1}" -f $url, $_.Exception.GetBaseException().Message)
        } finally {
            try { if ($client) { $client.Dispose() } } catch { }
            try { if ($handler) { $handler.Dispose() } } catch { }
        }
    }
    return [PSCustomObject]@{ Ok = $false; Url = ''; Code = 0; Ms = 0 }
}

function Test-DnsResolution {
    foreach ($h in @('www.cloudflare.com', 'chatgpt.com', 'www.msftconnecttest.com')) {
        try {
            $ips = [System.Net.Dns]::GetHostAddresses($h)
            if ($ips -and $ips.Count -gt 0) {
                Write-Log ("DNS resolution OK: {0} -> {1}" -f $h, $ips[0].IPAddressToString)
                return [PSCustomObject]@{ Ok = $true; Host = $h; Detail = $ips[0].IPAddressToString }
            }
        } catch {
            Write-Log ("DNS resolution failed for {0}: {1}" -f $h, $_.Exception.GetBaseException().Message)
        }
    }
    return [PSCustomObject]@{ Ok = $false; Host = ''; Detail = '' }
}

function Get-TunnelAdapters {
    $result = @()
    try {
        $adapters = @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
        foreach ($a in $adapters) {
            if ($a.InterfaceDescription -match 'WAN Miniport') { continue }
            $sig = '{0} {1}' -f $a.Name, $a.InterfaceDescription
            if ($sig -match 'Arman|Windscribe|Wintun|WireGuard|sing-box|singbox|V2Ray|Mihomo|Clash|OpenVPN|TAP-Windows|utun|Hiddify|Nekoray') {
                $result += $a
            }
        }
    } catch { }
    return $result
}

function Test-LiveSystemProxy {
    $s = Get-ProxySettings -Scope 'User'
    if ($s.ProxyEnable -ne 1 -or [string]::IsNullOrWhiteSpace($s.ProxyServer)) { return $false }
    $eps = @(Get-ProxyEndpoints -ProxyString $s.ProxyServer)
    if ($eps.Count -eq 0) { return $false }
    return (@($eps | Where-Object { Test-EndpointLive -Endpoint $_ }).Count -gt 0)
}

function Get-ArmanState {
    $path = Join-Path $env:LOCALAPPDATA 'Programs\Arman VPN\user-data\status.json'
    if (-not (Test-Path -LiteralPath $path)) {
        return [PSCustomObject]@{ Ok = $false; Active = $true; Accepting = $false; Reason = 'status file missing' }
    }
    try {
        $j = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
        $accepting = ($j.accepting -eq $true)
        return [PSCustomObject]@{ Ok = $true; Active = $accepting; Accepting = $accepting; Reason = [string]$j.reason }
    } catch {
        return [PSCustomObject]@{ Ok = $false; Active = $true; Accepting = $false; Reason = 'status parse error' }
    }
}

function Get-WindscribeStatus {
    if ($null -eq $script:DiagCache) { $script:DiagCache = @{} }
    if ($script:DiagCache.ContainsKey('WindscribeStatus')) { return $script:DiagCache['WindscribeStatus'] }
    $result = $null
    $cli = 'C:\Program Files\Windscribe\windscribe-cli.exe'
    if (-not (Test-Path -LiteralPath $cli)) {
        $result = [PSCustomObject]@{ Installed = $false; Ok = $false; Connection = ''; Firewall = ''; Internet = ''; Raw = '' }
    } else {
        try {
            $res = Invoke-CapturedProcess -FilePath $cli -Arguments 'status' -TimeoutMs 6000
            $out = (($res.StdOut + "`n" + $res.StdErr).Trim())
            if ($res.TimedOut) { $out = ($out + "`n[status timed out after 6s]").Trim() }
            $conn = ''; $fw = ''; $net = ''
            if ($out -match '(?m)^\s*Connection:\s*(.+?)\s*$') { $conn = $matches[1].Trim() }
            if ($out -match '(?m)^\s*Firewall:\s*(.+?)\s*$') { $fw = $matches[1].Trim() }
            if ($out -match '(?m)^\s*Internet:\s*(.+?)\s*$') { $net = $matches[1].Trim() }
            $ok = ((-not $res.TimedOut) -and [bool]($conn -or $fw))
            $result = [PSCustomObject]@{ Installed = $true; Ok = $ok; Connection = $conn; Firewall = $fw; Internet = $net; Raw = $out.Trim() }
        } catch {
            $result = [PSCustomObject]@{ Installed = $true; Ok = $false; Connection = ''; Firewall = ''; Internet = ''; Raw = '' }
        }
    }
    $script:DiagCache['WindscribeStatus'] = $result
    return $result
}

function Get-WindscribeGuiProcessIds {
    # Process IDs of the Windscribe desktop GUI (not WindscribeService.exe).
    $ids = New-Object System.Collections.ArrayList
    try {
        foreach ($p in @(Get-Process -Name 'Windscribe' -ErrorAction SilentlyContinue)) {
            if ($p -and @('WindscribeService', 'windscribe-cli') -notcontains [string]$p.ProcessName) { [void]$ids.Add([int]$p.Id) }
        }
    } catch { }
    return @($ids)
}

function Stop-NewWindscribeGui {
    # WindscribeService relaunches the Windscribe GUI when the service is restarted. Netmend does
    # not want to open that window behind the user's back, so it closes only GUI instances that
    # appeared after the run/task started; a window the user already had open is left untouched.
    param([int[]]$ExistingIds = @())
    $stopped = New-Object System.Collections.ArrayList
    $existing = @($ExistingIds)
    try {
        foreach ($p in @(Get-Process -Name 'Windscribe' -ErrorAction SilentlyContinue)) {
            if (-not $p) { continue }
            if (@('WindscribeService', 'windscribe-cli') -contains [string]$p.ProcessName) { continue }
            if ($existing -contains [int]$p.Id) { continue }
            try {
                Stop-Process -Id $p.Id -Force -ErrorAction Stop
                [void]$stopped.Add([int]$p.Id)
                Write-Log ("Closed Windscribe GUI window opened by the service restart (pid={0})" -f $p.Id)
            } catch {
                Write-Log ("Failed to close Windscribe GUI process pid={0}: {1}" -f $p.Id, $_.Exception.Message) 'WARN'
            }
        }
    } catch { }
    return @($stopped)
}

function Get-V2RayRootForPath {
    param([string]$ExePath)
    if ([string]::IsNullOrWhiteSpace($ExePath)) { return $null }
    $dir = Split-Path -Parent $ExePath
    for ($i = 0; $i -lt 5 -and $dir; $i++) {
        if (Test-Path -LiteralPath (Join-Path $dir 'v2rayN.exe') -PathType Leaf) { return $dir }
        $parent = Split-Path -Parent $dir
        if (-not $parent -or $parent -eq $dir) { break }
        $dir = $parent
    }
    return $null
}

function Get-V2RayCoreProcesses {
    $coreNames = @('xray', 'v2ray', 'sing-box', 'mihomo', 'clash', 'clash-meta', 'hysteria', 'hysteria2', 'tuic')
    $result = @()
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
        if (-not $p.Name) { continue }
        $base = [IO.Path]::GetFileNameWithoutExtension($p.Name).ToLowerInvariant()
        if ($coreNames -contains $base) {
            $root = Get-V2RayRootForPath -ExePath $p.ExecutablePath
            if ($root) {
                $result += [PSCustomObject]@{ ProcessId = [int]$p.ProcessId; Name = $p.Name; ExecutablePath = $p.ExecutablePath; Root = $root }
            }
        }
    }
    return $result
}

function Test-V2RayGuiRunning {
    return (@(Get-Process -Name 'v2rayN' -ErrorAction SilentlyContinue).Count -gt 0)
}

function Get-OrphanTunCandidates {
    if ($null -eq $script:DiagCache) { $script:DiagCache = @{} }
    if ($script:DiagCache.ContainsKey('OrphanTunCandidates')) { return $script:DiagCache['OrphanTunCandidates'] }
    $result = @()
    $arman = Get-ArmanState
    $ws = Get-WindscribeStatus
    $wsActive = ($ws.Ok -and ($ws.Connection -match '^(Connected|Connecting)'))
    $v2Gui = Test-V2RayGuiRunning
    $v2Cores = @(Get-V2RayCoreProcesses)
    $otherVpnGuis = @(Get-Process -Name 'clash', 'clash-verge', 'mihomo', 'hiddify', 'nekoray', 'nekobox' -ErrorAction SilentlyContinue).Count -gt 0
    $v2Busy = ($v2Gui -or $v2Cores.Count -gt 0 -or $otherVpnGuis)
    foreach ($a in @(Get-TunnelAdapters)) {
        $sig = '{0} {1}' -f $a.Name, $a.InterfaceDescription
        $candidate = $false
        if ($sig -match 'Arman') {
            if ($arman.Ok -and -not $arman.Active) { $candidate = $true }
        } elseif ($sig -match 'Windscribe') {
            if ($ws.Ok -and -not $wsActive) { $candidate = $true }
        } elseif ($sig -match 'V2Ray|Mihomo|Clash|sing-box|singbox|Hiddify|Nekoray') {
            if (-not $v2Busy) { $candidate = $true }
        } else {
            $candidate = $false
        }
        if (-not $candidate) { continue }
        $routes = @()
        try {
            $routes = @(Get-NetRoute -InterfaceIndex $a.ifIndex -ErrorAction SilentlyContinue | Where-Object { $_.DestinationPrefix -in @('0.0.0.0/0', '0.0.0.0/1', '128.0.0.0/1', '::/0', '::/1', '8000::/1') })
        } catch { }
        if ($routes.Count -gt 0) {
            $result += [PSCustomObject]@{ Adapter = $a; Routes = $routes; Signature = $sig }
        }
    }
    $script:DiagCache['OrphanTunCandidates'] = @($result)
    return $result
}

function Test-ActiveVpnExpected {
    if (Test-LiveSystemProxy) { return $true }
    $arman = Get-ArmanState
    $ws = Get-WindscribeStatus
    $wsActive = ($ws.Ok -and ($ws.Connection -match '^(Connected|Connecting)'))
    $v2Gui = Test-V2RayGuiRunning
    foreach ($a in @(Get-TunnelAdapters)) {
        $sig = '{0} {1}' -f $a.Name, $a.InterfaceDescription
        $routes = @()
        try {
            $routes = @(Get-NetRoute -InterfaceIndex $a.ifIndex -ErrorAction SilentlyContinue | Where-Object { $_.DestinationPrefix -in @('0.0.0.0/0', '0.0.0.0/1', '128.0.0.0/1', '::/0', '::/1', '8000::/1') })
        } catch { }
        if ($routes.Count -eq 0) { continue }
        if ($sig -match 'Arman' -and $arman.Active) { return $true }
        if ($sig -match 'Windscribe' -and $wsActive) { return $true }
        if ($sig -match 'V2Ray|Mihomo|Clash|sing-box|singbox|Hiddify|Nekoray' -and $v2Gui) { return $true }
    }
    return $false
}

function Get-PhysicalDnsIssues {
    $result = @()
    foreach ($a in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })) {
        $hasDefault = @(Get-NetRoute -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue).Count -gt 0
        if (-not $hasDefault) { continue }
        $servers = @()
        foreach ($fam in @('IPv4', 'IPv6')) {
            try {
                $servers += @((Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily $fam -ErrorAction SilentlyContinue).ServerAddresses | Where-Object { $_ })
            } catch { }
        }
        $hasLoop = $false
        foreach ($s in $servers) {
            $st = ([string]$s).Trim('[', ']')
            if ($st -eq '0.0.0.0' -or $st -eq '::') { $hasLoop = $true; continue }
            $ip = $null
            if ([System.Net.IPAddress]::TryParse($st, [ref]$ip) -and [System.Net.IPAddress]::IsLoopback($ip)) { $hasLoop = $true }
        }
        if ($hasLoop) {
            $result += [PSCustomObject]@{ Name = $a.Name; InterfaceIndex = $a.ifIndex; Servers = $servers }
        }
    }
    return $result
}

function Get-PendingProxyAdminTasks {
    # Pure decision helper: which admin-level proxy registrations must be purged?
    # Any non-direct WinHTTP proxy, any Machine-scope proxy variable and any registered
    # netsh portproxy rule are removed regardless of whether the target is alive or dead.
    param($WinHttpState, [object[]]$MachineEnvVars = @(), [object[]]$PortProxyRules = @())
    $tasks = New-Object System.Collections.Generic.List[string]
    if ($null -ne $WinHttpState -and $WinHttpState.Ok -and -not $WinHttpState.IsDirect) { $tasks.Add('winhttp_reset') }
    $machineEnvAny = @($MachineEnvVars | Where-Object { $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_.Value) }).Count -gt 0
    if ($machineEnvAny) { $tasks.Add('machine_env') }
    if (@($PortProxyRules | Where-Object { $null -ne $_ }).Count -gt 0) { $tasks.Add('portproxy_reset') }
    return @($tasks)
}

function Get-PendingAdminTasks {
    param([bool]$DirectOk, [bool]$DnsOk, [bool]$SystemOk = $false)
    $tasks = New-Object System.Collections.Generic.List[string]
    $proxyTasks = @(Get-PendingProxyAdminTasks -WinHttpState (Get-WinHttpProxyState) -MachineEnvVars @(Get-ProxyEnvVars -Scope 'Machine') -PortProxyRules @(Get-PortProxyRules))
    foreach ($pt in $proxyTasks) { $tasks.Add([string]$pt) }

    if (-not $DnsOk -and @(Get-PhysicalDnsIssues).Count -gt 0) { $tasks.Add('dns_reset') }

    $ws = Get-WindscribeStatus
    $wsGui = @(Get-Process -Name 'Windscribe' -ErrorAction SilentlyContinue).Count -gt 0
    if ($ws.Ok -and $ws.Connection -match '^Disconnected' -and $ws.Firewall -match '^On' -and -not $wsGui) {
        $tasks.Add('windscribe_cleanup')
    }

    if (@(Get-OrphanTunCandidates).Count -gt 0) { $tasks.Add('orphan_tun') }

    if (-not $DirectOk -and -not $SystemOk -and -not (Test-ActiveVpnExpected)) {
        $hasDefault = @(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue).Count -gt 0
        if ($hasDefault) {
            $tun = @(Get-TunnelAdapters)
            $wsAdapters = @($tun | Where-Object { ('{0} {1}' -f $_.Name, $_.InterfaceDescription) -match 'Windscribe' })
            if ($ws.Ok -and $ws.Connection -match '^Disconnected' -and $wsAdapters.Count -eq 0 -and (Get-Service -Name 'WindscribeService' -ErrorAction SilentlyContinue)) {
                $tasks.Add('windscribe_service_restart')
            }
            $arman = Get-ArmanState
            $armanAdapters = @($tun | Where-Object { ('{0} {1}' -f $_.Name, $_.InterfaceDescription) -match 'Arman' })
            if ($arman.Ok -and -not $arman.Accepting -and $armanAdapters.Count -eq 0 -and (Get-Service -Name 'ArmanVPNTun' -ErrorAction SilentlyContinue)) {
                $tasks.Add('arman_tun_restart')
            }
        }
    }
    return @($tasks | Select-Object -Unique)
}

function Get-AdminTaskPersianSummary {
    param([string[]]$Tasks)
    $names = @()
    foreach ($t in $Tasks) {
        switch ($t) {
            'winhttp_reset' { $names += 'پروکسی WinHTTP' }
            'machine_env' { $names += 'متغیرهای پروکسی سیستم' }
            'portproxy_reset' { $names += 'قاعده‌های پورت‌پروکسی ویندوز' }
            'dns_reset' { $names += 'تنظیمات DNS' }
            'windscribe_cleanup' { $names += 'فایروال جاماندهٔ Windscribe' }
            'orphan_tun' { $names += 'آداپتور TUN جامانده' }
            'windscribe_service_restart' { $names += 'سرویس Windscribe' }
            'arman_tun_restart' { $names += 'سرویس TUN آرمان' }
            default { $names += $t }
        }
    }
    return ($names -join '، ')
}

function Write-InitialDiagnostics {
    Reset-ListenerSnapshot
    $listenerPorts = Get-ListenerPorts
    $known = @(@(10808, 10810, 10820, 10830, 7890, 7891, 10809) | Where-Object { $listenerPorts.Contains([int]$_) })
    Write-Log ("Initial TCP LISTEN on known proxy ports: {0}" -f $(if ($known.Count -gt 0) { $known -join ', ' } else { 'none' }))
    $u = Get-ProxySettings -Scope 'User'
    Write-Log ("Initial WinINET: ProxyEnable={0} ProxyServer='{1}' AutoConfigURL='{2}'" -f $u.ProxyEnable, (Protect-ProxyCredentials $u.ProxyServer), (Protect-ProxyCredentials $u.AutoConfigURL))
    foreach ($blob in @(Get-ConnectionsValues -Scope 'User')) {
        $p = ConvertFrom-ConnectionBlob -Bytes $blob.Bytes
        if ($p) {
            Write-Log ("Initial connection '{0}': flags=0x{1:X} proxy='{2}' pac='{3}' len={4}" -f $blob.Name, $p.Flags, (Protect-ProxyCredentials $p.Proxy), (Protect-ProxyCredentials $p.Pac), $blob.Bytes.Length)
        } else {
            Write-Log ("Initial connection '{0}': unparsed len={1}" -f $blob.Name, $blob.Bytes.Length)
        }
    }
    $w = Get-WinHttpProxyState
    Write-Log ("Initial WinHTTP: ok={0} direct={1} proxy='{2}' deadLoopback={3}" -f $w.Ok, $w.IsDirect, (Protect-ProxyCredentials $w.ProxyString), $w.IsDeadLoopback)
    foreach ($e in @(Get-ProxyEnvVars -Scope 'User')) { Write-Log ("Initial user env proxy: {0}={1}" -f $e.Name, (Protect-ProxyCredentials $e.Value)) }
    foreach ($e in @(Get-ProxyEnvVars -Scope 'Machine')) { Write-Log ("Initial machine env proxy: {0}={1}" -f $e.Name, (Protect-ProxyCredentials $e.Value)) }
    $ws = Get-WindscribeStatus
    if ($ws.Installed) { Write-Log ("Windscribe status: ok={0} connection='{1}' firewall='{2}' internet='{3}'" -f $ws.Ok, $ws.Connection, $ws.Firewall, $ws.Internet) }
    $arman = Get-ArmanState
    Write-Log ("Arman status: ok={0} accepting={1} active={2} reason='{3}'" -f $arman.Ok, $arman.Accepting, $arman.Active, $arman.Reason)
}
