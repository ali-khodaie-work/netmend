# Full Windows proxy cleanup: every registered proxy address/port is purged on every run,
# whether it is dormant, dead, or currently enabled. Nothing here probes liveness: stale and
# active proxy settings are both removed. Backups, log redaction and -DryRun are handled by
# the caller (Invoke-UserProxyCleanup) and by the admin tasks that reuse the helpers below.

$script:CleanupProxyEnvPattern = '(?i)^(http|https|all|ftp|socks|ws|wss)_proxy$'

function Format-ProxyHostPort {
    param([string]$HostName = '', [int]$Port = 0)
    $h = ([string]$HostName).Trim()
    if (-not $h) { return '' }
    if ($h.Contains(':') -and -not ($h.StartsWith('[') -and $h.EndsWith(']'))) { $h = '[' + $h + ']' }
    if ($Port -gt 0) { return ('{0}:{1}' -f $h, $Port) }
    return $h
}

function Get-ProxyAddressLabels {
    # Turns any proxy-ish value (host:port, scheme=host:port, URL with user:pass@, PAC URL) into
    # credential-free endpoint labels such as 127.0.0.1:10810 or [::1]:7890.
    param([string]$Value)
    $labels = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrWhiteSpace($Value)) { return @($labels) }
    foreach ($ep in @(Get-ProxyEndpoints -ProxyString $Value)) {
        $label = Format-ProxyHostPort -HostName $ep.Host -Port $ep.Port
        if ($label -and -not $labels.Contains($label)) { [void]$labels.Add($label) }
    }
    if ($labels.Count -eq 0) {
        $fallback = Protect-ProxyCredentials $Value.Trim()
        if ($fallback) { [void]$labels.Add($fallback) }
    }
    return @($labels)
}

function New-ProxyCleanupFindings {
    return [PSCustomObject]@{
        Addresses = New-Object System.Collections.ArrayList
        Notes     = New-Object System.Collections.ArrayList
    }
}

function Add-ProxyCleanupAddress {
    param(
        $Findings,
        [string]$Address,
        [string]$Kind = 'proxy',
        [string]$Source = '',
        [string]$LogDetail = ''
    )
    if ($null -eq $Findings -or [string]::IsNullOrWhiteSpace($Address)) { return }
    $display = $Address.Trim()
    $key = $display.ToLowerInvariant()
    $item = $null
    foreach ($a in $Findings.Addresses) {
        if ($a.Key -eq $key) { $item = $a; break }
    }
    if ($null -eq $item) {
        $item = [PSCustomObject]@{
            Key      = $key
            Address  = $display
            Kind     = $Kind
            Sources  = New-Object System.Collections.ArrayList
            Details  = New-Object System.Collections.ArrayList
        }
        [void]$Findings.Addresses.Add($item)
    } elseif ($Kind -eq 'proxy') {
        $item.Kind = 'proxy'
    }
    if ($Source -and -not $item.Sources.Contains($Source)) { [void]$item.Sources.Add($Source) }
    if ($LogDetail -and -not $item.Details.Contains($LogDetail)) { [void]$item.Details.Add($LogDetail) }
}

function Add-ProxyCleanupNote {
    param(
        $Findings,
        [string]$Key,
        [string]$RealText,
        [string]$DryText,
        [string]$Source = '',
        [string]$LogDetail = ''
    )
    if ($null -eq $Findings) { return }
    if ([string]::IsNullOrWhiteSpace($Key)) { $Key = [Guid]::NewGuid().ToString('N') }
    foreach ($n in $Findings.Notes) {
        if ($n.Key -eq $Key) { return }
    }
    [void]$Findings.Notes.Add([PSCustomObject]@{
        Key      = $Key
        RealText = $RealText
        DryText  = $DryText
        Source   = $Source
        Detail   = $LogDetail
    })
}

function Get-ProxyCleanupReportLines {
    # User-facing report lines. Real runs use the exact sentence the user asked for, for example:
    #   آدرس پروکسی قدیمی 127.0.0.1:10810 از تنظیمات ویندوز پاک شد.
    # Dry runs never claim that something was removed.
    param($Findings, [bool]$DryRun = $false)
    $lines = New-Object System.Collections.Generic.List[string]
    if ($null -eq $Findings) { return @($lines) }
    foreach ($item in $Findings.Addresses) {
        $prefix = if ($item.Kind -eq 'pac') { 'آدرس PAC قدیمی' } else { 'آدرس پروکسی قدیمی' }
        if ($DryRun) {
            $lines.Add(('{0} {1} در تنظیمات ویندوز پیدا شد؛ در حالت آزمایشی پاک نشد.' -f $prefix, $item.Address))
        } else {
            $lines.Add(('{0} {1} از تنظیمات ویندوز پاک شد.' -f $prefix, $item.Address))
        }
    }
    foreach ($n in $Findings.Notes) {
        $text = if ($DryRun) { $n.DryText } else { $n.RealText }
        $lines.Add(([string]$text).TrimEnd('.') + '.')
    }
    return @($lines)
}

function Get-ProxyCleanupLogLines {
    param($Findings, [bool]$DryRun = $false)
    $lines = New-Object System.Collections.Generic.List[string]
    if ($null -eq $Findings) { return @($lines) }
    foreach ($item in $Findings.Addresses) {
        $kind = if ($item.Kind -eq 'pac') { 'PAC address' } else { 'Old proxy address' }
        $state = if ($DryRun) { 'found (dry-run, not removed)' } else { 'removed from Windows settings' }
        $sources = @($item.Sources) -join '; '
        $details = @($item.Details) -join '; '
        $lines.Add(('{0} {1}: {2} | sources={3} | details={4}' -f $kind, $item.Address, $state, $sources, $details))
    }
    foreach ($n in $Findings.Notes) {
        $state = if ($DryRun) { 'found (dry-run, not removed)' } else { 'removed' }
        $lines.Add(('Proxy setting note: {0} | {1} | {2}' -f $state, $n.Detail, $n.Source))
    }
    return @($lines)
}

function Write-ProxyCleanupFindings {
    # Writes detailed English lines to the log file and friendly Persian lines to the report/UI.
    param($Findings, [bool]$DryRun = $false)
    $reportLines = @(Get-ProxyCleanupReportLines -Findings $Findings -DryRun $DryRun)
    foreach ($line in @(Get-ProxyCleanupLogLines -Findings $Findings -DryRun $DryRun)) { Write-Log $line }
    foreach ($line in $reportLines) { Add-Report $line }
    return $reportLines
}

function Add-ProxyEnvFindings {
    param($Findings, [object[]]$EnvVars, [string]$ScopeLabel = 'کاربر', [string]$LogScope = 'user')
    foreach ($e in @($EnvVars)) {
        if ($null -eq $e) { continue }
        $val = [string]$e.Value
        if ([string]::IsNullOrWhiteSpace($val)) { continue }
        $safe = Protect-ProxyCredentials $val.Trim()
        foreach ($label in @(Get-ProxyAddressLabels -Value $val)) {
            Add-ProxyCleanupAddress -Findings $Findings -Address $label -Kind 'proxy' -Source ('متغیر محیطی {0} {1}' -f $ScopeLabel, $e.Name) -LogDetail ('{0} env {1}={2}' -f $LogScope, $e.Name, $safe)
        }
    }
}

function Add-WinHttpCleanupFindings {
    param($Findings, $WinHttpState)
    if ($null -eq $WinHttpState -or -not $WinHttpState.Ok -or $WinHttpState.IsDirect) { return }
    $raw = [string]$WinHttpState.ProxyString
    if (-not [string]::IsNullOrWhiteSpace($raw)) {
        $safe = Protect-ProxyCredentials $raw.Trim()
        foreach ($label in @(Get-ProxyAddressLabels -Value $raw)) {
            Add-ProxyCleanupAddress -Findings $Findings -Address $label -Kind 'proxy' -Source 'پروکسی WinHTTP' -LogDetail ("WinHTTP ProxyServer='{0}'" -f $safe)
        }
    } else {
        Add-ProxyCleanupNote -Findings $Findings -Key 'winhttp-proxy' -RealText 'تنظیم پروکسی WinHTTP بدون آدرس پاک شد' -DryText 'تنظیم پروکسی WinHTTP بدون آدرس در حالت آزمایشی پاک نشد' -Source 'پروکسی WinHTTP' -LogDetail 'WinHTTP configured without a parsable proxy server'
    }
}

function Add-PortProxyCleanupFindings {
    param($Findings, [object[]]$Rules)
    foreach ($r in @($Rules)) {
        if ($null -eq $r) { continue }
        Add-ProxyCleanupAddress -Findings $Findings -Address ([string]$r.ListenText) -Kind 'proxy' -Source ('قاعدهٔ پورت‌پروکسی ویندوز ({0})' -f $r.Summary) -LogDetail ('portproxy {0} -> {1} (listen {2}, connect {3})' -f $r.ListenText, $r.ConnectText, $r.ListenFamily, $r.ConnectFamily)
    }
}

function Get-ProxyCleanupPreviewLines {
    # Dry-run preview for admin-level proxy registrations (WinHTTP, Machine environment, portproxy).
    param([string[]]$Tasks = @())
    $findings = New-ProxyCleanupFindings
    if ($Tasks -contains 'winhttp_reset') {
        Add-WinHttpCleanupFindings -Findings $findings -WinHttpState (Get-WinHttpProxyState)
    }
    if ($Tasks -contains 'machine_env') {
        $vars = @(Get-ProxyEnvVars -Scope 'Machine' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.Value) })
        Add-ProxyEnvFindings -Findings $findings -EnvVars $vars -ScopeLabel 'سیستم' -LogScope 'machine'
    }
    if ($Tasks -contains 'portproxy_reset') {
        Add-PortProxyCleanupFindings -Findings $findings -Rules @(Get-PortProxyRules)
    }
    return @(Get-ProxyCleanupReportLines -Findings $findings -DryRun $true)
}

function ConvertFrom-PortProxyShowOutput {
    # Parses `netsh interface portproxy show all`. Data rows are four whitespace-separated tokens
    # (listen address, listen port, connect address, connect port), independent of Windows locale.
    param([string]$Text)
    $rules = New-Object System.Collections.ArrayList
    if ([string]::IsNullOrWhiteSpace($Text)) { return @($rules) }
    $listenFamily = ''
    $connectFamily = ''
    foreach ($rawLine in ($Text -split "`r?`n")) {
        $line = $rawLine.Trim()
        if (-not $line) { continue }
        $fm = [regex]::Match($line, '(?i)^Listen on\s+(ipv[46])\s*:?\s+Connect to\s+(ipv[46])')
        if ($fm.Success) {
            $listenFamily = $fm.Groups[1].Value.ToLowerInvariant()
            $connectFamily = $fm.Groups[2].Value.ToLowerInvariant()
            continue
        }
        $dm = [regex]::Match($line, '^(\S+)\s+(\d+)\s+(\S+)\s+(\d+)$')
        if (-not $dm.Success) { continue }
        $la = $dm.Groups[1].Value
        $lp = [int]$dm.Groups[2].Value
        $ca = $dm.Groups[3].Value
        $cp = [int]$dm.Groups[4].Value
        $listenText = Format-ProxyHostPort -HostName $la -Port $lp
        $connectText = Format-ProxyHostPort -HostName $ca -Port $cp
        [void]$rules.Add([PSCustomObject]@{
            ListenFamily   = $listenFamily
            ConnectFamily  = $connectFamily
            ListenAddress  = $la
            ListenPort     = $lp
            ConnectAddress = $ca
            ConnectPort    = $cp
            ListenText     = $listenText
            ConnectText    = $connectText
            Summary        = ('{0} → {1}' -f $listenText, $connectText)
        })
    }
    return @($rules)
}

function Get-PortProxyRules {
    $raw = ''
    try {
        $raw = (& netsh.exe interface portproxy show all 2>&1 | Out-String)
    } catch {
        Write-Log ("portproxy query failed: {0}" -f $_.Exception.Message) 'WARN'
        return @()
    }
    return @(ConvertFrom-PortProxyShowOutput -Text $raw)
}

function Clear-InheritedProxyEnv {
    # Removes proxy variables inherited from the launching shell for THIS process only. It cannot
    # and does not change the parent process; persistent values are cleaned from the registry.
    $removed = New-Object System.Collections.ArrayList
    $vars = [Environment]::GetEnvironmentVariables([EnvironmentVariableTarget]::Process)
    $names = @()
    foreach ($key in $vars.Keys) {
        $name = [string]$key
        if ($name -match $script:CleanupProxyEnvPattern) { $names += $name }
    }
    foreach ($name in ($names | Sort-Object)) {
        $val = [string]$vars[$name]
        if ([string]::IsNullOrWhiteSpace($val)) { continue }
        [Environment]::SetEnvironmentVariable($name, $null, [EnvironmentVariableTarget]::Process)
        # Some PowerShell 7 builds on CI leave the variable present with an empty value; make sure
        # it is fully gone through the Env: provider too.
        if (-not [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($name, [EnvironmentVariableTarget]::Process))) {
            try { Remove-Item -LiteralPath ('Env:' + $name) -Force -ErrorAction SilentlyContinue } catch { }
        }
        [void]$removed.Add([PSCustomObject]@{ Name = $name; Value = $val })
    }
    return @($removed)
}

function Get-UserProxyCleanupPlan {
    # Pure planning step: takes the current user settings, connection blobs and user env vars and
    # returns every change that the full cleanup must apply. No registry or network access here.
    param($Settings, [object[]]$Connections = @(), [object[]]$EnvVars = @())
    $findings = New-ProxyCleanupFindings
    $topChanges = New-Object System.Collections.ArrayList
    $blobWrites = New-Object System.Collections.ArrayList
    $envNames = New-Object System.Collections.ArrayList
    $warnings = New-Object System.Collections.ArrayList

    # 1. WinINET top-level values: ProxyEnable, ProxyServer, AutoConfigURL.
    if ($null -ne $Settings) {
        $proxyEnable = 0
        try { $proxyEnable = [int]$Settings.ProxyEnable } catch { $proxyEnable = 0 }
        $proxyServer = ''
        if ($null -ne $Settings.ProxyServer) { $proxyServer = [string]$Settings.ProxyServer }
        $pacUrl = ''
        if ($null -ne $Settings.AutoConfigURL) { $pacUrl = [string]$Settings.AutoConfigURL }
        $hasProxy = -not [string]::IsNullOrWhiteSpace($proxyServer)
        $hasPac = -not [string]::IsNullOrWhiteSpace($pacUrl)

        if ($hasProxy) {
            $safeProxy = Protect-ProxyCredentials $proxyServer.Trim()
            foreach ($label in @(Get-ProxyAddressLabels -Value $proxyServer)) {
                Add-ProxyCleanupAddress -Findings $findings -Address $label -Kind 'proxy' -Source 'تنظیمات پروکسی کاربر' -LogDetail ("WinINET ProxyServer='{0}'" -f $safeProxy)
            }
            [void]$topChanges.Add([PSCustomObject]@{ Name = 'ProxyServer'; Value = ''; Kind = 'String' })
        }
        if ($hasPac) {
            $safePac = Protect-ProxyCredentials $pacUrl.Trim()
            Add-ProxyCleanupAddress -Findings $findings -Address $safePac -Kind 'pac' -Source 'تنظیمات PAC کاربر' -LogDetail ("WinINET AutoConfigURL='{0}'" -f $safePac)
            [void]$topChanges.Add([PSCustomObject]@{ Name = 'AutoConfigURL'; Value = ''; Kind = 'String' })
        }
        if ($proxyEnable -ne 0) {
            if (-not $hasProxy) {
                Add-ProxyCleanupNote -Findings $findings -Key 'wininet-proxyenable' -RealText 'تنظیم پروکسی فعال بدون آدرس در تنظیمات ویندوز خاموش شد' -DryText 'تنظیم پروکسی فعال بدون آدرس در تنظیمات ویندوز پیدا شد؛ در حالت آزمایشی خاموش نشد' -Source 'تنظیمات پروکسی کاربر' -LogDetail 'WinINET ProxyEnable=1 with empty ProxyServer'
            }
            [void]$topChanges.Add([PSCustomObject]@{ Name = 'ProxyEnable'; Value = 0; Kind = 'DWord' })
        }
    }

    # 2. Every connection blob: DefaultConnectionSettings, SavedLegacySettings, VPN blobs, ...
    foreach ($blob in @($Connections)) {
        if ($null -eq $blob) { continue }
        $name = [string]$blob.Name
        $bytes = $null
        try { $bytes = [byte[]]$blob.Bytes } catch { $bytes = $null }
        if ($null -eq $bytes) {
            [void]$warnings.Add(("connection blob '{0}' has no binary payload; skipped" -f $name))
            continue
        }
        $parsed = ConvertFrom-ConnectionBlob -Bytes $bytes
        if ($null -eq $parsed) {
            [void]$warnings.Add(("connection blob '{0}' could not be parsed; left untouched" -f $name))
            continue
        }
        $flags = [uint32]$parsed.Flags
        $proxyStr = [string]$parsed.Proxy
        $pacStr = [string]$parsed.Pac
        $hasProxy = -not [string]::IsNullOrWhiteSpace($proxyStr)
        $hasPac = -not [string]::IsNullOrWhiteSpace($pacStr)
        $proxyFlag = (($flags -band 2) -ne 0)
        $pacFlag = (($flags -band 4) -ne 0)
        if (-not ($hasProxy -or $hasPac -or $proxyFlag -or $pacFlag)) { continue }

        # Keep bypass rules, trailing bytes and the auto-detect bit; drop proxy, PAC and both flags.
        $newFlags = if (($flags -band 8) -ne 0) { [uint32]9 } else { [uint32]1 }
        [byte[]]$newBytes = New-CleanConnectionBlob -Parsed $parsed -NewFlags $newFlags
        $check = ConvertFrom-ConnectionBlob -Bytes $newBytes
        if ($null -eq $check -or -not [string]::IsNullOrEmpty($check.Proxy) -or -not [string]::IsNullOrEmpty($check.Pac) -or (($check.Flags -band 6) -ne 0)) {
            [void]$warnings.Add(("connection blob '{0}' rebuild validation failed; skipped" -f $name))
            continue
        }

        $source = ('اتصال «{0}»' -f $name)
        $detail = ("connection blob '{0}' flags=0x{1:X} proxy='{2}' pac='{3}'" -f $name, $flags, (Protect-ProxyCredentials $proxyStr.Trim()), (Protect-ProxyCredentials $pacStr.Trim()))
        $anyLabel = $false
        if ($hasProxy) {
            foreach ($label in @(Get-ProxyAddressLabels -Value $proxyStr)) {
                Add-ProxyCleanupAddress -Findings $findings -Address $label -Kind 'proxy' -Source $source -LogDetail $detail
                $anyLabel = $true
            }
        }
        if ($hasPac) {
            Add-ProxyCleanupAddress -Findings $findings -Address (Protect-ProxyCredentials $pacStr.Trim()) -Kind 'pac' -Source $source -LogDetail $detail
            $anyLabel = $true
        }
        if (-not $anyLabel) {
            Add-ProxyCleanupNote -Findings $findings -Key ('blob-' + $name.ToLowerInvariant()) -RealText ('تنظیم پروکسی اتصال «{0}» بدون آدرس پاک شد' -f $name) -DryText ('تنظیم پروکسی اتصال «{0}» بدون آدرس در حالت آزمایشی پاک نشد' -f $name) -Source $source -LogDetail $detail
        }
        [void]$blobWrites.Add([PSCustomObject]@{ Name = $name; Bytes = $newBytes })
    }

    # 3. User proxy environment variables (any value: dead, live, loopback or remote).
    $presentEnv = @($EnvVars | Where-Object { $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_.Value) })
    Add-ProxyEnvFindings -Findings $findings -EnvVars $presentEnv -ScopeLabel 'کاربر' -LogScope 'user'
    foreach ($e in $presentEnv) {
        $n = [string]$e.Name
        if ($n -and -not $envNames.Contains($n)) { [void]$envNames.Add($n) }
    }

    return [PSCustomObject]@{
        Findings     = $findings
        TopChanges   = @($topChanges)
        BlobWrites   = @($blobWrites)
        EnvNames     = @($envNames)
        Warnings     = @($warnings)
        TopChanged   = ($topChanges.Count -gt 0)
        BlobsChanged = ($blobWrites.Count -gt 0)
        EnvChanged   = ($envNames.Count -gt 0)
        WouldChange  = (($topChanges.Count + $blobWrites.Count + $envNames.Count) -gt 0)
    }
}

function Invoke-UserProxyCleanup {
    # Applies the complete non-admin cleanup in one pass, with a backup before the first write,
    # a single WinINet refresh and a single environment broadcast. No network probes are needed.
    $dry = [bool]$script:DryRun
    $settings = Get-ProxySettings -Scope 'User'
    $connections = @(Get-ConnectionsValues -Scope 'User')
    $envVars = @(Get-ProxyEnvVars -Scope 'User')
    $plan = Get-UserProxyCleanupPlan -Settings $settings -Connections $connections -EnvVars $envVars

    foreach ($w in @($plan.Warnings)) { Write-Log ('Proxy cleanup warning: ' + $w) 'WARN' }

    $changed = $false
    if ($plan.WouldChange -and -not $dry) {
        Ensure-Backup
        foreach ($c in @($plan.TopChanges)) {
            Set-InetValue -Name $c.Name -Value $c.Value -Kind $c.Kind -Scope 'User'
            Write-Log ("WinINET user cleanup applied: {0}={1}" -f $c.Name, $c.Value)
        }
        foreach ($b in @($plan.BlobWrites)) {
            Set-ConnectionBlob -Name $b.Name -Bytes $b.Bytes -Scope 'User'
            Write-Log ("Connection blob cleaned: '{0}' (newLen={1})" -f $b.Name, $b.Bytes.Length)
        }
        foreach ($n in @($plan.EnvNames)) {
            Remove-ProxyEnvVar -Name $n -Scope 'User'
            Write-Log ("User proxy env var removed: {0}" -f $n)
        }
        if ($plan.TopChanged -or $plan.BlobsChanged) { Invoke-WinInetRefresh }
        if ($plan.EnvChanged) { Send-EnvironmentChange }
        # One short settle instead of a DNS flush/sleep: proxy settings are pushed synchronously.
        Start-Sleep -Milliseconds 120
        Reset-ListenerSnapshot
        $changed = $true
    }

    $reportLines = @(Write-ProxyCleanupFindings -Findings $plan.Findings -DryRun $dry)
    $hasFindings = ((@($plan.Findings.Addresses).Count + @($plan.Findings.Notes).Count) -gt 0)
    return [PSCustomObject]@{
        Changed      = $changed
        WouldChange  = [bool]$plan.WouldChange
        HasFindings  = $hasFindings
        TopChanged   = [bool]$plan.TopChanged
        BlobsChanged = [bool]$plan.BlobsChanged
        EnvChanged   = [bool]$plan.EnvChanged
        DryRun       = $dry
        Lines        = @($reportLines)
        Warnings     = @($plan.Warnings)
    }
}
