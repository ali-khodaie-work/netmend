# Admin-only repairs (run in an elevated PowerShell child) and UAC launcher

function New-TaskResult {
    param([string]$Task, [string]$Status, [string]$Message, [string[]]$Lines = @())
    return [PSCustomObject]@{ Task = $Task; Status = $Status; Message = $Message; Lines = @($Lines) }
}

function Write-ProxyCleanupAdminResult {
    param($Findings, [string]$Task, [string]$Message)
    $report = @(Get-ProxyCleanupReportLines -Findings $Findings -DryRun $false)
    foreach ($line in @(Get-ProxyCleanupLogLines -Findings $Findings -DryRun $false)) { Write-Log $line }
    return (New-TaskResult -Task $Task -Status 'ok' -Message $Message -Lines $report)
}

function Restart-WinService {
    param([string]$Name, [int]$TimeoutSec = 8)
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (-not $svc) { return $false }
    try {
        Stop-Service -Name $Name -Force -ErrorAction Stop
        $svc.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Stopped, [TimeSpan]::FromSeconds($TimeoutSec))
        Start-Sleep -Milliseconds 700
        Start-Service -Name $Name -ErrorAction Stop
        $svc.Refresh()
        $svc.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Running, [TimeSpan]::FromSeconds($TimeoutSec))
        return $true
    } catch {
        Write-Log ("Service restart failed for {0}: {1}" -f $Name, $_.Exception.Message) 'WARN'
        return $false
    }
}

function Invoke-AdminWinHttpReset {
    $task = 'winhttp_reset'
    $w = Get-WinHttpProxyState
    if (-not ($w.Ok -and -not $w.IsDirect)) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'WinHTTP از قبل مستقیم بود؛ تغییری لازم نبود.'
    }
    $findings = New-ProxyCleanupFindings
    Add-WinHttpCleanupFindings -Findings $findings -WinHttpState $w
    Ensure-Backup
    $out = (& netsh.exe winhttp reset proxy 2>&1 | Out-String).Trim()
    $code = $LASTEXITCODE
    Write-Log ("netsh winhttp reset proxy exit={0} output={1}" -f $code, $out)
    $w2 = Get-WinHttpProxyState
    if ($code -eq 0 -and $w2.Ok -and $w2.IsDirect) {
        return (Write-ProxyCleanupAdminResult -Findings $findings -Task $task -Message 'پروکسی WinHTTP پاک شد و WinHTTP مستقیم شد.')
    }
    return New-TaskResult -Task $task -Status 'failed' -Message 'پاک‌سازی پروکسی WinHTTP ناموفق بود.'
}

function Invoke-AdminMachineEnv {
    $task = 'machine_env'
    $vars = @(Get-ProxyEnvVars -Scope 'Machine' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.Value) })
    if ($vars.Count -eq 0) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'متغیر محیطی پروکسی در سطح سیستم پیدا نشد.'
    }
    $findings = New-ProxyCleanupFindings
    Add-ProxyEnvFindings -Findings $findings -EnvVars $vars -ScopeLabel 'سیستم' -LogScope 'machine'
    Ensure-Backup
    foreach ($e in $vars) {
        Remove-ProxyEnvVar -Name $e.Name -Scope 'Machine'
        Write-Log ("Machine proxy env var removed: {0}" -f $e.Name)
    }
    Send-EnvironmentChange
    return (Write-ProxyCleanupAdminResult -Findings $findings -Task $task -Message 'متغیرهای محیطی پروکسی سطح سیستم پاک شدند و برای برنامه‌های جدید اعمال می‌شود.')
}

function Invoke-AdminPortProxyReset {
    $task = 'portproxy_reset'
    $rules = @(Get-PortProxyRules)
    if ($rules.Count -eq 0) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'قاعدهٔ پورت‌پروکسی ثبت‌شده‌ای در ویندوز پیدا نشد.'
    }
    $findings = New-ProxyCleanupFindings
    Add-PortProxyCleanupFindings -Findings $findings -Rules $rules
    Ensure-Backup
    $out = (& netsh.exe interface portproxy reset 2>&1 | Out-String).Trim()
    $code = $LASTEXITCODE
    Write-Log ("netsh interface portproxy reset exit={0} output={1}" -f $code, $out)
    $left = @(Get-PortProxyRules)
    if ($code -eq 0 -and $left.Count -eq 0) {
        return (Write-ProxyCleanupAdminResult -Findings $findings -Task $task -Message ('قاعده‌های پورت‌پروکسی ویندوز پاک شدند ({0} قاعده).' -f $rules.Count))
    }
    return New-TaskResult -Task $task -Status 'failed' -Message 'پاک‌سازی قاعده‌های پورت‌پروکسی ویندوز ناموفق بود.'
}

function Invoke-AdminDnsReset {
    $task = 'dns_reset'
    $dns = Test-DnsResolution
    if ($dns.Ok) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'حل نام دامنه‌ها سالم بود؛ DNS تغییر نکرد.'
    }
    $issues = @(Get-PhysicalDnsIssues)
    if ($issues.Count -eq 0) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'DNS روی آداپتور فعال به آدرس محلیِ خراب تنظیم نشده بود.'
    }
    Ensure-Backup
    $done = @()
    foreach ($issue in $issues) {
        $old = ($issue.Servers -join ', ')
        try {
            Set-DnsClientServerAddress -InterfaceIndex $issue.InterfaceIndex -ResetServerAddresses -ErrorAction Stop
            $done += $issue.Name
            Write-Log ("Reset DNS to automatic on adapter '{0}' (ifIndex={1}); old servers: {2}" -f $issue.Name, $issue.InterfaceIndex, $old)
        } catch {
            Write-Log ("Failed to reset DNS on '{0}': {1}" -f $issue.Name, $_.Exception.Message) 'WARN'
        }
    }
    if ($done.Count -eq 0) {
        return New-TaskResult -Task $task -Status 'failed' -Message 'ریست کردن تنظیمات DNS ناموفق بود.'
    }
    Clear-NetCaches
    Start-Sleep -Seconds 2
    $dns2 = Test-DnsResolution
    if ($dns2.Ok) {
        return New-TaskResult -Task $task -Status 'ok' -Message ('تنظیمات DNS آداپتور «{0}» به حالت خودکار برگشت و حل نام دامنه‌ها درست شد.' -f ($done -join '، '))
    }
    return New-TaskResult -Task $task -Status 'ok' -Message ('تنظیمات DNS آداپتور «{0}» به حالت خودکار برگشت؛ ولی تست حل نام هنوز موفق نشد.' -f ($done -join '، '))
}

function Invoke-AdminWindscribeCleanup {
    $task = 'windscribe_cleanup'
    $ws = Get-WindscribeStatus
    $guiOpen = @(Get-Process -Name 'Windscribe' -ErrorAction SilentlyContinue).Count -gt 0
    if (-not ($ws.Ok -and $ws.Connection -match '^Disconnected' -and $ws.Firewall -match '^On' -and -not $guiOpen)) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'فایروال Windscribe در وضعیت جامانده نبود؛ تغییری نکرد.'
    }
    $cli = 'C:\Program Files\Windscribe\windscribe-cli.exe'
    if (-not (Test-Path -LiteralPath $cli)) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'ابزار خط فرمان Windscribe پیدا نشد.'
    }
    Ensure-Backup
    $wsGuiBefore = @(Get-WindscribeGuiProcessIds)
    try {
        $cap = Invoke-CapturedProcess -FilePath $cli -Arguments 'firewall off' -TimeoutMs 8000
        $out = ($cap.StdOut + ' ' + $cap.StdErr).Trim()
        Write-Log ("windscribe-cli firewall off exit={0} timedOut={1} output: {2}" -f $cap.ExitCode, $cap.TimedOut, $out)
        Start-Sleep -Seconds 2
        $ws2 = Get-WindscribeStatus
        if ($ws2.Ok -and $ws2.Firewall -match '^Off') {
            return New-TaskResult -Task $task -Status 'ok' -Message 'فایروال جاماندهٔ Windscribe در حالت قطع خاموش شد و مسیر اینترنت آزاد شد.'
        }
        if ($ws2.Ok -and -not ($ws2.Connection -match '^(Connected|Connecting)') -and (Get-Service -Name 'WindscribeService' -ErrorAction SilentlyContinue)) {
            Write-Log 'windscribe-cli firewall off did not take effect; restarting WindscribeService'
            [void](Restart-WinService -Name 'WindscribeService' -TimeoutSec 10)
            Start-Sleep -Seconds 3
            $ws3 = Get-WindscribeStatus
            if ($ws3.Ok -and $ws3.Firewall -match '^Off') {
                return New-TaskResult -Task $task -Status 'ok' -Message 'سرویس Windscribe ری‌استارت شد و فایروال جاماندهٔ آن خاموش شد.'
            }
            return New-TaskResult -Task $task -Status 'failed' -Message 'فایروال Windscribe خاموش نشد (احتمالاً گزینهٔ Always on در تنظیمات Windscribe فعال است).'
        }
        return New-TaskResult -Task $task -Status 'failed' -Message 'خاموش‌کردن فایروال Windscribe ناموفق بود.'
    } finally {
        [void](Stop-NewWindscribeGui -ExistingIds $wsGuiBefore)
    }
}

function Invoke-AdminOrphanTun {
    $task = 'orphan_tun'
    $cands = @(Get-OrphanTunCandidates)
    if ($cands.Count -eq 0) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'آداپتور TUN جامانده‌ای پیدا نشد.'
    }
    Ensure-Backup
    $names = @()
    foreach ($c in $cands) {
        try {
            Disable-NetAdapter -InputObject $c.Adapter -Confirm:$false -ErrorAction Stop
            $names += $c.Adapter.Name
            Write-Log ("Disabled orphan TUN adapter '{0}' ({1}) ifIndex={2}" -f $c.Adapter.Name, $c.Adapter.InterfaceDescription, $c.Adapter.ifIndex)
        } catch {
            Write-Log ("Failed to disable orphan TUN adapter '{0}': {1}" -f $c.Adapter.Name, $_.Exception.Message) 'WARN'
        }
    }
    if ($names.Count -gt 0) {
        Start-Sleep -Seconds 2
        return New-TaskResult -Task $task -Status 'ok' -Message ('آداپتور TUN جامانده غیرفعال شد: {0}' -f ($names -join '، '))
    }
    return New-TaskResult -Task $task -Status 'failed' -Message 'غیرفعال‌کردن آداپتور TUN جامانده ناموفق بود.'
}

function Invoke-AdminWindscribeServiceRestart {
    $task = 'windscribe_service_restart'
    $ws = Get-WindscribeStatus
    $wsAdapters = @(Get-TunnelAdapters | Where-Object { ('{0} {1}' -f $_.Name, $_.InterfaceDescription) -match 'Windscribe' })
    if (-not ($ws.Ok -and $ws.Connection -match '^Disconnected' -and $wsAdapters.Count -eq 0)) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'سرویس Windscribe در وضعیت قابل ری‌استارت نبود؛ دست‌نخورده ماند.'
    }
    Ensure-Backup
    $wsGuiBefore = @(Get-WindscribeGuiProcessIds)
    try {
        if (Restart-WinService -Name 'WindscribeService' -TimeoutSec 10) {
            Start-Sleep -Seconds 2
            return New-TaskResult -Task $task -Status 'ok' -Message 'سرویس Windscribe ری‌استارت شد.'
        }
        return New-TaskResult -Task $task -Status 'failed' -Message 'ری‌استارت سرویس Windscribe ناموفق بود.'
    } finally {
        # Restarting the service can relaunch the Windscribe GUI; close only a newly opened window.
        Start-Sleep -Milliseconds 400
        [void](Stop-NewWindscribeGui -ExistingIds $wsGuiBefore)
    }
}

function Invoke-AdminArmanTunRestart {
    $task = 'arman_tun_restart'
    $arman = Get-ArmanState
    $armanAdapters = @(Get-TunnelAdapters | Where-Object { ('{0} {1}' -f $_.Name, $_.InterfaceDescription) -match 'Arman' })
    if (-not ($arman.Ok -and -not $arman.Accepting -and $armanAdapters.Count -eq 0)) {
        return New-TaskResult -Task $task -Status 'skipped' -Message 'سرویس TUN آرمان در وضعیت قابل ری‌استارت نبود؛ دست‌نخورده ماند.'
    }
    Ensure-Backup
    if (Restart-WinService -Name 'ArmanVPNTun' -TimeoutSec 10) {
        Start-Sleep -Seconds 2
        return New-TaskResult -Task $task -Status 'ok' -Message 'سرویس TUN آرمان ری‌استارت شد.'
    }
    return New-TaskResult -Task $task -Status 'failed' -Message 'ری‌استارت سرویس TUN آرمان ناموفق بود.'
}

function Invoke-AdminTaskBatch {
    param([string]$RequestFile, [string]$ResultFile, [string]$LogFile)
    $script:NoGui = $true
    $script:DryRun = $false
    if ($LogFile) { $script:LogFile = $LogFile }
    $results = New-Object System.Collections.ArrayList
    $errorText = ''
    try {
        $req = [IO.File]::ReadAllText($RequestFile) | ConvertFrom-Json
        $tasks = @($req.Tasks)
        Write-Log ("Admin batch started: tasks={0}" -f ($tasks -join ','))
        foreach ($t in $tasks) {
            $res = $null
            try {
                switch ([string]$t) {
                    'winhttp_reset' { $res = Invoke-AdminWinHttpReset }
                    'machine_env' { $res = Invoke-AdminMachineEnv }
                    'portproxy_reset' { $res = Invoke-AdminPortProxyReset }
                    'dns_reset' { $res = Invoke-AdminDnsReset }
                    'windscribe_cleanup' { $res = Invoke-AdminWindscribeCleanup }
                    'orphan_tun' { $res = Invoke-AdminOrphanTun }
                    'windscribe_service_restart' { $res = Invoke-AdminWindscribeServiceRestart }
                    'arman_tun_restart' { $res = Invoke-AdminArmanTunRestart }
                    default { $res = New-TaskResult -Task ([string]$t) -Status 'skipped' -Message 'وظیفهٔ ناشناخته نادیده گرفته شد.' }
                }
            } catch {
                $res = New-TaskResult -Task ([string]$t) -Status 'failed' -Message ('خطا در اجرای اصلاح عمیق: ' + $_.Exception.Message)
                Write-Log ("Admin task {0} exception: {1}" -f $t, $_.Exception.Message) 'WARN'
            }
            [void]$results.Add($res)
            Write-Log ("Admin task {0}: status={1} message={2}" -f $res.Task, $res.Status, $res.Message)
        }
    } catch {
        $errorText = $_.Exception.Message
        Write-Log ("Admin batch fatal error: {0}" -f $errorText) 'WARN'
    }
    try { Clear-NetCaches } catch { }
    $out = [ordered]@{
        CompletedAt = (Get-Date).ToString('o')
        Error       = $errorText
        Results     = @($results.ToArray())
    }
    try {
        [IO.File]::WriteAllText($ResultFile, ($out | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($false)))
    } catch {
        Write-Log ("Failed to write admin result file: {0}" -f $_.Exception.Message) 'WARN'
    }
}

function Invoke-AdminBatch {
    param([string[]]$Tasks)
    $id = '{0}-{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'), ([Guid]::NewGuid().ToString('N').Substring(0, 8))
    $reqPath = Join-Path $env:TEMP ("netmend-req-$id.json")
    $resPath = Join-Path $env:TEMP ("netmend-res-$id.json")
    $reqObj = [ordered]@{ Tasks = @($Tasks); CreatedAt = (Get-Date).ToString('o') }
    try {
        [IO.File]::WriteAllText($reqPath, ($reqObj | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))
        $argLine = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "{0}" -AdminTask -RequestFile "{1}" -ResultFile "{2}" -LogFile "{3}"' -f $script:EntryScript, $reqPath, $resPath, $script:LogFile
        Write-Log ("Launching elevated admin batch: {0}" -f ($Tasks -join ','))
        $proc = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -Verb RunAs -ArgumentList $argLine -PassThru -Wait -ErrorAction Stop
        if (Test-Path -LiteralPath $resPath) {
            $obj = [IO.File]::ReadAllText($resPath) | ConvertFrom-Json
            $err = ''
            if ($obj.Error) { $err = [string]$obj.Error }
            return [PSCustomObject]@{ Canceled = $false; Error = $err; Results = @($obj.Results) }
        }
        return [PSCustomObject]@{ Canceled = $false; Error = ("نتیجه‌ای از بخش ادمین دریافت نشد (کد خروج {0})." -f $proc.ExitCode); Results = @() }
    } catch {
        $msg = $_.Exception.Message
        $canceled = ($msg -match '(?i)cancel|canceled|cancelled|لغو|1223|0x800704C7')
        Write-Log ("Elevation failed/canceled: {0}" -f $msg) 'WARN'
        return [PSCustomObject]@{ Canceled = $canceled; Error = $msg; Results = @() }
    } finally {
        Remove-Item -LiteralPath $reqPath, $resPath -Force -ErrorAction SilentlyContinue
    }
}
