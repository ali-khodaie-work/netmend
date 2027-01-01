# Common helpers: logging, registry, proxy parsing, backup, WinINET refresh

$script:InetSubKey = 'Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$script:ConnectionsSubKey = 'Software\Microsoft\Windows\CurrentVersion\Internet Settings\Connections'
$script:EnvUserSubKey = 'Environment'
$script:EnvMachineSubKey = 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'

function Write-Log {
    param([string]$Message, [string]$Level = 'INFO')
    $line = '[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    try { Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 -ErrorAction Stop } catch { }
    # Never write to the success pipeline here: callers rely on function return values.
    if ($script:NoGui) { try { [Console]::Out.WriteLine($line) } catch { } }
}

function Add-Report {
    param([string]$Message, [string]$Level = 'INFO')
    Write-Log -Message $Message -Level $Level
    if (-not $script:NoGui) {
        [void]$script:UiBuffer.Add($Message)
        Update-UiLog
    }
}

function Get-RegRoot {
    param([string]$Scope = 'User')
    if ($Scope -eq 'Machine') { return [Microsoft.Win32.Registry]::LocalMachine }
    return [Microsoft.Win32.Registry]::CurrentUser
}

function Get-InetValue {
    param([string]$Name, [string]$Scope = 'User')
    $root = Get-RegRoot $Scope
    $key = $root.OpenSubKey($script:InetSubKey, $false)
    if (-not $key) { return $null }
    try { return $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) }
    finally { $key.Close() }
}

function Set-InetValue {
    param([string]$Name, $Value, [Microsoft.Win32.RegistryValueKind]$Kind = 'String', [string]$Scope = 'User')
    $root = Get-RegRoot $Scope
    $key = $root.OpenSubKey($script:InetSubKey, $true)
    if (-not $key) { $key = $root.CreateSubKey($script:InetSubKey) }
    try { $key.SetValue($Name, $Value, $Kind) }
    finally { if ($key) { $key.Close() } }
}

function Get-ProxySettings {
    param([string]$Scope = 'User')
    $peRaw = Get-InetValue -Name 'ProxyEnable' -Scope $Scope
    $psRaw = Get-InetValue -Name 'ProxyServer' -Scope $Scope
    $pacRaw = Get-InetValue -Name 'AutoConfigURL' -Scope $Scope
    $pe = 0
    if ($null -ne $peRaw) { try { $pe = [int]$peRaw } catch { $pe = 0 } }
    $ps = ''
    if ($null -ne $psRaw) { $ps = [string]$psRaw }
    $pac = ''
    if ($null -ne $pacRaw) { $pac = [string]$pacRaw }
    return [PSCustomObject]@{
        Scope         = $Scope
        ProxyEnable   = $pe
        ProxyServer   = $ps
        AutoConfigURL = $pac
    }
}

function Set-ConnectionBlob {
    param([string]$Name, [byte[]]$Bytes, [string]$Scope = 'User')
    $root = Get-RegRoot $Scope
    $key = $root.OpenSubKey($script:ConnectionsSubKey, $true)
    if (-not $key) { $key = $root.CreateSubKey($script:ConnectionsSubKey) }
    try { $key.SetValue($Name, [byte[]]$Bytes, [Microsoft.Win32.RegistryValueKind]::Binary) }
    finally { if ($key) { $key.Close() } }
}

function Get-ConnectionsValues {
    param([string]$Scope = 'User')
    $root = Get-RegRoot $Scope
    $key = $root.OpenSubKey($script:ConnectionsSubKey, $false)
    if (-not $key) { return }
    try {
        foreach ($name in $key.GetValueNames()) {
            $kind = $key.GetValueKind($name)
            if ($kind -eq [Microsoft.Win32.RegistryValueKind]::Binary) {
                $val = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                if ($val -is [byte[]]) {
                    [PSCustomObject]@{ Name = $name; Bytes = [byte[]]$val }
                }
            }
        }
    } finally { $key.Close() }
}

function ConvertFrom-ConnectionBlob {
    param([byte[]]$Bytes)
    if ($null -eq $Bytes -or $Bytes.Length -lt 16) { return $null }
    try {
        $version = [BitConverter]::ToUInt32($Bytes, 0)
        $counter = [BitConverter]::ToUInt32($Bytes, 4)
        $flags = [BitConverter]::ToUInt32($Bytes, 8)
        $plen = [BitConverter]::ToUInt32($Bytes, 12)
        if ((16L + [int64]$plen + 4L) -gt $Bytes.Length) { return $null }
        $offset = 16
        $proxy = ''
        if ($plen -gt 0) { $proxy = [Text.Encoding]::ASCII.GetString($Bytes, $offset, [int]$plen) }
        $offset += [int]$plen
        $blen = [BitConverter]::ToUInt32($Bytes, $offset); $offset += 4
        if (($offset + [int64]$blen + 4L) -gt $Bytes.Length) { return $null }
        $bypass = ''
        if ($blen -gt 0) { $bypass = [Text.Encoding]::ASCII.GetString($Bytes, $offset, [int]$blen) }
        $offset += [int]$blen
        $alen = [BitConverter]::ToUInt32($Bytes, $offset); $offset += 4
        if (($offset + [int64]$alen) -gt $Bytes.Length) { return $null }
        $pac = ''
        if ($alen -gt 0) { $pac = [Text.Encoding]::ASCII.GetString($Bytes, $offset, [int]$alen) }
        $offset += [int]$alen
        $trailLen = $Bytes.Length - $offset
        $trailing = New-Object byte[] $trailLen
        if ($trailLen -gt 0) { [Array]::Copy($Bytes, $offset, $trailing, 0, $trailLen) }
        return [PSCustomObject]@{
            Version   = $version
            Counter   = $counter
            Flags     = $flags
            Proxy     = $proxy
            Bypass    = $bypass
            Pac       = $pac
            Trailing  = $trailing
            RawLength = $Bytes.Length
        }
    } catch { return $null }
}

function New-CleanConnectionBlob {
    param($Parsed, [uint32]$NewFlags)
    $bypassBytes = [Text.Encoding]::ASCII.GetBytes([string]$Parsed.Bypass)
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    try {
        $bw.Write([uint32]$Parsed.Version)
        $bw.Write([uint32]$Parsed.Counter)
        $bw.Write([uint32]$NewFlags)
        $bw.Write([uint32]0)
        $bw.Write([uint32]$bypassBytes.Length)
        if ($bypassBytes.Length -gt 0) { $bw.Write($bypassBytes) }
        $bw.Write([uint32]0)
        if ($Parsed.Trailing -and $Parsed.Trailing.Length -gt 0) { $bw.Write([byte[]]$Parsed.Trailing) }
        $bw.Flush()
        [byte[]]$result = $ms.ToArray()
        return ,$result
    } finally {
        $bw.Close(); $ms.Close()
    }
}

function Test-LoopbackHost {
    param([string]$HostName)
    if ([string]::IsNullOrWhiteSpace($HostName)) { return $false }
    $h = $HostName.Trim()
    $h = $h.Trim('[', ']')
    if ($h -ieq 'localhost') { return $true }
    $ip = $null
    if ([System.Net.IPAddress]::TryParse($h, [ref]$ip)) { return [System.Net.IPAddress]::IsLoopback($ip) }
    return $false
}

function Protect-ProxyCredentials {
    # Hide URL credentials before a proxy/PAC value is written to logs or reports.
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $safe = $Text -replace '(?i)([a-z][a-z0-9+.-]*://)[^/;\s]*@', '$1***@'
    $safe = $safe -replace '(?i)((?:https?|socks[45h]?|ftp|wss?)=)[^/;\s]*@', '$1***@'
    # Also mask the bare user:password@host:port form accepted by some proxy variables.
    if ($safe -match '^[^/;\s=]+@[^/;\s=]+$') { $safe = ($safe -replace '^.*@', '***@') }
    return $safe
}

function Get-ProxyEndpoints {
    param([string]$ProxyString)
    $list = New-Object System.Collections.Generic.List[object]
    if ([string]::IsNullOrWhiteSpace($ProxyString)) { return $list }
    foreach ($part in ($ProxyString -split ';')) {
        $s = $part.Trim()
        if (-not $s) { continue }
        $raw = $s
        $scheme = ''
        if ($s -match '^([A-Za-z][A-Za-z0-9+.-]*)=(.+)$') {
            $scheme = $matches[1]; $s = $matches[2].Trim()
        } elseif ($s -match '^([A-Za-z][A-Za-z0-9+.-]*)://(.+)$') {
            $scheme = $matches[1]; $s = $matches[2].Trim()
        }
        $s = ($s -split '/')[0]
        # Credentials can appear as user:password@host:port; never treat them as part of the host.
        $at = $s.LastIndexOf('@')
        if ($at -ge 0) { $s = $s.Substring($at + 1) }
        $hostName = ''
        $port = 0
        if ($s -match '^\[([^\]]+)\]:(\d+)$') {
            $hostName = $matches[1]; $port = [int]$matches[2]
        } elseif ($s -match '^([^:]+):(\d+)$') {
            $hostName = $matches[1]; $port = [int]$matches[2]
        } elseif ($s -match '^([^:]+)$') {
            $hostName = $matches[1]
            if ($scheme -ieq 'http') { $port = 80 } elseif ($scheme -ieq 'https') { $port = 443 }
        } else {
            $hostName = $s
        }
        $isLoop = Test-LoopbackHost $hostName
        $list.Add([PSCustomObject]@{
            Raw        = $raw
            Scheme     = $scheme
            Host       = $hostName
            Port       = $port
            IsLoopback = $isLoop
        }) | Out-Null
    }
    return $list
}

function Reset-ListenerSnapshot {
    $script:ListenerPortsCache = $null
    $script:ListenerPortsTime = [DateTime]::MinValue
}

function Get-ListenerPorts {
    $now = [DateTime]::UtcNow
    if ($null -ne $script:ListenerPortsCache -and (($now - $script:ListenerPortsTime).TotalMilliseconds -lt 1500)) {
        return $script:ListenerPortsCache
    }
    $ports = New-Object 'System.Collections.Generic.HashSet[int]'
    try {
        $eps = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
        foreach ($ep in $eps) { [void]$ports.Add([int]$ep.Port) }
    } catch { }
    $script:ListenerPortsCache = $ports
    $script:ListenerPortsTime = $now
    return $ports
}

function Test-LoopbackPortListening {
    param([int]$Port)
    if ($Port -le 0) { return $false }
    $ports = Get-ListenerPorts
    # Deliberately conservative: any TCP LISTEN socket on the port counts as alive.
    return $ports.Contains($Port)
}

function Test-TcpPort {
    param([string]$HostName, [int]$Port, [int]$TimeoutMs = 350)
    if ($Port -le 0) { return $false }
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect($HostName, $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs)) { return $false }
        $client.EndConnect($iar)
        return $client.Connected
    } catch { return $false }
    finally { try { $client.Close() } catch { } }
}

function Test-EndpointLive {
    param($Endpoint)
    if ($null -eq $Endpoint -or $Endpoint.Port -le 0) { return $false }
    if ($Endpoint.IsLoopback) {
        # Loopback proxies are judged only by the presence of a LISTEN socket, not a single connect attempt.
        return (Test-LoopbackPortListening -Port $Endpoint.Port)
    }
    return (Test-TcpPort -HostName $Endpoint.Host -Port $Endpoint.Port)
}

function Get-DeadLoopbackProxyInfo {
    param([string]$ProxyString)
    $eps = @(Get-ProxyEndpoints -ProxyString $ProxyString)
    if ($eps.Count -eq 0) { return $null }
    $loop = @($eps | Where-Object { $_.IsLoopback })
    if ($loop.Count -ne $eps.Count) {
        return [PSCustomObject]@{ Applicable = $false; AnyLive = $false; Endpoints = $eps; DeadText = '' }
    }
    $live = @($loop | Where-Object { Test-EndpointLive -Endpoint $_ })
    $deadText = (@($loop | ForEach-Object { '{0}:{1}' -f $_.Host, $_.Port }) -join ', ')
    return [PSCustomObject]@{
        Applicable = $true
        AnyLive    = ($live.Count -gt 0)
        Endpoints  = $loop
        DeadText   = $deadText
    }
}

function Test-DeadLocalPac {
    param([string]$PacUrl)
    if ([string]::IsNullOrWhiteSpace($PacUrl)) { return $false }
    $u = $PacUrl.Trim()
    if ($u -match '^(?i)https?://') {
        try { $uri = [Uri]$u } catch { return $false }
        if (Test-LoopbackHost $uri.Host) {
            $port = $uri.Port
            if ($port -le 0) { if ($uri.Scheme -ieq 'https') { $port = 443 } else { $port = 80 } }
            return (-not (Test-LoopbackPortListening -Port $port))
        }
        return $false
    }
    if ($u -match '^(?i)file://') {
        try { $uri = [Uri]$u; $path = $uri.LocalPath } catch { return $false }
        return (-not (Test-Path -LiteralPath $path))
    }
    if ($u -match '^[A-Za-z]:\\' -or $u.StartsWith('\\')) {
        return (-not (Test-Path -LiteralPath $u))
    }
    return $false
}

function Get-ProxyEnvVars {
    param([string]$Scope = 'User')
    $root = Get-RegRoot $Scope
    $sub = if ($Scope -eq 'Machine') { $script:EnvMachineSubKey } else { $script:EnvUserSubKey }
    $key = $root.OpenSubKey($sub, $false)
    if (-not $key) { return }
    try {
        foreach ($name in $key.GetValueNames()) {
            if ($name -match '^(?i)(http|https|all|ftp|socks|ws|wss)_proxy$') {
                $val = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                if ($val -is [string]) {
                    [PSCustomObject]@{ Name = $name; Value = $val; Scope = $Scope }
                }
            }
        }
    } finally { $key.Close() }
}

function Remove-ProxyEnvVar {
    param([string]$Name, [string]$Scope = 'User')
    if ($Scope -eq 'Machine') {
        [Environment]::SetEnvironmentVariable($Name, $null, [EnvironmentVariableTarget]::Machine)
    } else {
        [Environment]::SetEnvironmentVariable($Name, $null, [EnvironmentVariableTarget]::User)
    }
}

function Send-EnvironmentChange {
    try {
        if (-not ('Netmend.NativeMethods' -as [type])) { Invoke-WinInetRefresh }
        $res = [UIntPtr]::Zero
        [void][Netmend.NativeMethods]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Environment', 2, 1000, [ref]$res)
    } catch { Write-Log "Environment broadcast warning: $($_.Exception.Message)" 'WARN' }
}

function Invoke-WinInetRefresh {
    if (-not ('Netmend.NativeMethods' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Netmend {
    public static class NativeMethods {
        [DllImport("wininet.dll", SetLastError = true)]
        public static extern bool InternetSetOption(IntPtr hInternet, int dwOption, IntPtr lpBuffer, int dwBufferLength);
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
    }
}
'@ -ErrorAction SilentlyContinue
    }
    try {
        [void][Netmend.NativeMethods]::InternetSetOption([IntPtr]::Zero, 39, [IntPtr]::Zero, 0)
        [void][Netmend.NativeMethods]::InternetSetOption([IntPtr]::Zero, 37, [IntPtr]::Zero, 0)
        $res = [UIntPtr]::Zero
        [void][Netmend.NativeMethods]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Internet Settings', 2, 1000, [ref]$res)
    } catch { Write-Log "WinINet refresh warning: $($_.Exception.Message)" 'WARN' }
}

function Clear-NetCaches {
    try { Clear-DnsClientCache -ErrorAction SilentlyContinue } catch { }
    try { & ipconfig.exe /flushdns 2>$null | Out-Null } catch { }
}

function ConvertFrom-WinHttpShowProxyOutput {
    # Parses `netsh winhttp show proxy` output. Windows translations may localize "Direct access"
    # and the field labels, so fall back to finding any host:port endpoint and treat a successful
    # response with no endpoint as direct access.
    param([string]$Text)
    $raw = [string]$Text
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return [PSCustomObject]@{ Ok = $false; Raw = ''; ProxyString = ''; IsDirect = $false }
    }
    $isDirect = ($raw -match '(?i)Direct access')
    $proxyString = ''
    if ($raw -match '(?im)^\s*Proxy Server\(s\)\s*:\s*(.+?)\s*$') {
        $proxyString = $matches[1].Trim()
    } elseif (-not $isDirect) {
        $m = [regex]::Match($raw, '(?i)(?:[a-z0-9_]+=)?(?:\[[0-9a-f:]+\]|[a-z0-9_][a-z0-9_.\-]*):\d{1,5}')
        if ($m.Success) { $proxyString = $m.Value }
    }
    if (-not $proxyString -and -not $isDirect) { $isDirect = $true }
    return [PSCustomObject]@{ Ok = $true; Raw = $raw.Trim(); ProxyString = $proxyString; IsDirect = $isDirect }
}

function Get-WinHttpProxyState {
    $raw = ''
    $code = -1
    try {
        $raw = (& netsh.exe winhttp show proxy 2>&1 | Out-String)
        $code = $LASTEXITCODE
    } catch {
        return [PSCustomObject]@{ Ok = $false; Raw = ''; ProxyString = ''; IsDirect = $false; IsDeadLoopback = $false }
    }
    if ($code -ne 0 -or [string]::IsNullOrWhiteSpace($raw)) {
        return [PSCustomObject]@{ Ok = $false; Raw = $raw.Trim(); ProxyString = ''; IsDirect = $false; IsDeadLoopback = $false }
    }
    $parsed = ConvertFrom-WinHttpShowProxyOutput -Text $raw
    $proxyString = [string]$parsed.ProxyString
    $dead = $false
    if ($proxyString) {
        $info = Get-DeadLoopbackProxyInfo -ProxyString $proxyString
        if ($info -and $info.Applicable -and -not $info.AnyLive) { $dead = $true }
    }
    return [PSCustomObject]@{ Ok = [bool]$parsed.Ok; Raw = [string]$parsed.Raw; ProxyString = $proxyString; IsDirect = [bool]$parsed.IsDirect; IsDeadLoopback = $dead }
}

function Ensure-Backup {
    if ($script:BackupDone) { return }
    try {
        if (-not (Test-Path -LiteralPath $script:BackupDir)) { New-Item -ItemType Directory -Path $script:BackupDir -Force | Out-Null }
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        $connUser = @(Get-ConnectionsValues -Scope 'User' | ForEach-Object { @{ Name = $_.Name; Base64 = [Convert]::ToBase64String($_.Bytes) } })
        $connMachine = @(Get-ConnectionsValues -Scope 'Machine' | ForEach-Object { @{ Name = $_.Name; Base64 = [Convert]::ToBase64String($_.Bytes) } })
        $envUser = @(Get-ProxyEnvVars -Scope 'User' | ForEach-Object { @{ Name = $_.Name; Value = $_.Value } })
        $envMachine = @(Get-ProxyEnvVars -Scope 'Machine' | ForEach-Object { @{ Name = $_.Name; Value = $_.Value } })
        $portProxy = @()
        try { $portProxy = @(Get-PortProxyRules | ForEach-Object { @{ Listen = $_.ListenText; Connect = $_.ConnectText; ListenFamily = $_.ListenFamily; ConnectFamily = $_.ConnectFamily } }) } catch { }
        $dnsItems = @()
        foreach ($a in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })) {
            $v4 = @(); $v6 = @()
            try { $v4 = @((Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses | Where-Object { $_ }) } catch { }
            try { $v6 = @((Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue).ServerAddresses | Where-Object { $_ }) } catch { }
            $dnsItems += @{ Name = $a.Name; InterfaceIndex = $a.ifIndex; DnsV4 = $v4; DnsV6 = $v6 }
        }
        $winhttp = Get-WinHttpProxyState
        $obj = [ordered]@{
            CreatedAt         = (Get-Date).ToString('o')
            UserProxy         = (Get-ProxySettings -Scope 'User')
            MachineProxy      = (Get-ProxySettings -Scope 'Machine')
            UserConnections   = $connUser
            MachineConnections = $connMachine
            UserEnv           = $envUser
            MachineEnv        = $envMachine
            WinHttp           = $winhttp
            PortProxy         = $portProxy
            Dns               = $dnsItems
        }
        $jsonPath = Join-Path $script:BackupDir ('backup-{0}.json' -f $stamp)
        [IO.File]::WriteAllText($jsonPath, ($obj | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding($false)))
        try { & reg.exe export 'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings' (Join-Path $script:BackupDir ('wininet-user-{0}.reg' -f $stamp)) /y 2>$null | Out-Null } catch { }
        try { & reg.exe export 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings\Connections' (Join-Path $script:BackupDir ('winhttp-machine-{0}.reg' -f $stamp)) /y 2>$null | Out-Null } catch { }
        try { & reg.exe export 'HKLM\SYSTEM\CurrentControlSet\Services\PortProxy' (Join-Path $script:BackupDir ('portproxy-{0}.reg' -f $stamp)) /y 2>$null | Out-Null } catch { }
        $script:BackupDone = $true
        Write-Log "Backup created: $jsonPath"
    } catch {
        Write-Log "Backup failed: $($_.Exception.Message)" 'WARN'
        # Refuse to modify settings when the backup could not be written.
        throw ("ایجاد نسخهٔ پشتیبان ناموفق بود؛ برای ایمنی هیچ تغییری اعمال نشد: " + $_.Exception.Message)
    }
}
