# Orchestration: safe non-admin repair, connectivity verification, elevation only when required.

function Get-ConnectivitySnapshot {
    $direct = Test-DirectInternet
    $system = Test-SystemInternet
    $dns = Test-DnsResolution
    return [PSCustomObject]@{
        Direct = $direct
        System = $system
        Dns    = $dns
    }
}

function Write-ConnectivityReport {
    param($Snapshot, [string]$Heading = 'نتیجهٔ آزمایش اتصال:')
    $directText = if ($Snapshot.Direct.Ok) { 'برقرار ✓' } else { 'برقرار نیست ✗' }
    $systemText = if ($Snapshot.System.Ok) { 'برقرار ✓' } else { 'برقرار نیست ✗' }
    $dnsText = if ($Snapshot.Dns.Ok) { 'سالم ✓' } else { 'ناموفق ✗' }
    Add-Report $Heading
    Add-Report ("• اتصال مستقیم (بدون پروکسی): " + $directText)
    Add-Report ("• اتصال از مسیر تنظیمات سیستم: " + $systemText)
    Add-Report ("• حل نام دامنه (DNS): " + $dnsText)
}

function Invoke-RepairWorkflow {
    if ($script:Busy) { return $null }
    $script:Busy = $true
    $script:BackupDone = $false
    try { Set-UiBusy -BusyValue $true } catch { }
    $summary = $null
    try {
        $script:UiBuffer.Clear()
        try { Reset-UiChecks } catch { }
        Write-Log '================ RUN START ================'
        Add-Report ("شروع بررسی — {0}" -f (Get-Date -Format 'yyyy/MM/dd HH:mm:ss'))
        if ($script:DryRun) { Add-Report 'حالت آزمایشی (DryRun): هیچ تنظیمی تغییر داده نمی‌شود و پنجرهٔ UAC نمایش داده نمی‌شود.' }

        # Phase 1: lightweight local diagnostics and non-admin cleanup.
        Set-UiStatus -Text 'در حال بررسی تنظیمات پروکسی و VPN…' -Detail 'پاک‌سازی جامانده‌های غیرفعال: پروکسی کاربر، اتصال‌ها، PAC و متغیرهای محیطی' -Kind 'Info' -Progress 10
        Write-InitialDiagnostics

        $windowsChanged = $false
        $envChanged = $false

        if (Repair-OrphanV2RayCores) { $windowsChanged = $true }
        if (Fix-TopLevelProxy) { $windowsChanged = $true }
        if (Repair-ConnectionBlobs) { $windowsChanged = $true }
        if (Repair-ProxyEnv -Scope 'User') { $windowsChanged = $true; $envChanged = $true }

        if ($windowsChanged) {
            if (-not $script:DryRun) {
                Invoke-WinInetRefresh
                if ($envChanged) { Send-EnvironmentChange }
                Clear-NetCaches
                Start-Sleep -Milliseconds 350
                Reset-ListenerSnapshot
            }
        } else {
            Add-Report 'در تنظیمات پروکسی کاربر، تنظیمات اتصال‌ها و متغیرهای محیطیِ کاربر، موردی برای تعمیر پیدا نشد.'
        }

        # OpenCode stores proxy variables for its background service in service.json.
        Set-UiStatus -Text 'در حال بررسی تنظیمات پروکسی OpenCode…' -Detail 'هماهنگ‌کردن پروکسی ذخیره‌شدهٔ OpenCode با اتصال فعلی' -Kind 'Info' -Progress 30
        $openCode = Repair-OpenCodeProxy
        $openCodeStatus = [string]$openCode.Status
        $openCodeChanged = [bool]$openCode.Changed
        if ($openCode.Message) {
            if ($openCodeStatus -eq 'error') { Add-Report $openCode.Message 'WARN' } else { Add-Report $openCode.Message }
        }
        Write-Log ("OpenCode result: status={0} changed={1} backup={2}" -f $openCodeStatus, $openCodeChanged, $openCode.BackupPath)
        try {
            switch ($openCodeStatus) {
                'fixed' { Set-UiOpenCode -State 'Fixed' }
                'ok' { Set-UiOpenCode -State 'Ok' }
                'clean' { Set-UiOpenCode -State 'Clean' }
                'dryrun-update' { Set-UiOpenCode -State 'DryRun' }
                'dryrun-clear' { Set-UiOpenCode -State 'DryRun' }
                'notfound' { Set-UiOpenCode -State 'None' }
                'noconfig' { Set-UiOpenCode -State 'None' }
                default { Set-UiOpenCode -State 'Warn' }
            }
        } catch { }

        $changedUser = ($windowsChanged -or $openCodeChanged)
        # In dry-run, OpenCode reports an issue it would fix without touching the file; treat it as a finding
        # for the dry-run summary even though nothing changed on disk.
        $openCodeWouldChange = ($openCodeStatus -eq 'dryrun-update' -or $openCodeStatus -eq 'dryrun-clear')

        # Phase 2: verify real connectivity (direct + normal Windows system path + DNS).
        Set-UiStatus -Text 'در حال آزمایش اتصال اینترنت…' -Detail 'بررسی اتصال مستقیم، مسیر عادی سیستم و حل نام دامنه‌ها' -Kind 'Info' -Progress 48
        $snap = Get-ConnectivitySnapshot
        $directOk = [bool]$snap.Direct.Ok
        $systemOk = [bool]$snap.System.Ok
        $dnsOk = [bool]$snap.Dns.Ok
        Write-ConnectivityReport -Snapshot $snap -Heading 'نتیجهٔ آزمایش اتصال پس از تعمیرات سطح کاربر:'
        try { Set-UiChecks -Direct $directOk -System $systemOk -Dns $dnsOk } catch { }

        # Phase 3: admin-only leftovers, only if something concrete needs them.
        $attempted = New-Object 'System.Collections.Generic.HashSet[string]'
        $anyAdminRun = $false
        $anyAdminFix = $false
        $adminCanceled = $false
        $adminFailed = $false

        if ($script:DryRun) {
            $preview = @(Get-PendingAdminTasks -DirectOk $directOk -DnsOk $dnsOk -SystemOk $systemOk)
            if ($preview.Count -gt 0) {
                $previewText = Get-AdminTaskPersianSummary -Tasks @($preview | ForEach-Object { [string]$_ })
                Add-Report ("در حالت آزمایشی، این موارد نیازمند دسترسی مدیر تشخیص داده شد: {0}" -f $previewText) 'WARN'
            } else {
                Add-Report 'جامانده‌ای در سطح سیستم (WinHTTP، DNS، فایروال Windscribe یا آداپتور TUN) پیدا نشد.'
            }
        } else {
            for ($round = 0; $round -lt 2; $round++) {
                $rawPending = @(Get-PendingAdminTasks -DirectOk $directOk -DnsOk $dnsOk -SystemOk $systemOk)
                $newTasks = @($rawPending | Where-Object { -not $attempted.Contains([string]$_) })
                if ($newTasks.Count -eq 0) {
                    if ($round -eq 0) {
                        Add-Report 'جامانده‌ای در سطح سیستم (WinHTTP، DNS، فایروال Windscribe یا آداپتور TUN) پیدا نشد.'
                    }
                    break
                }
                $taskSummary = Get-AdminTaskPersianSummary -Tasks @($newTasks | ForEach-Object { [string]$_ })
                if ($round -eq 0) {
                    Add-Report ("برای پاک‌سازی جامانده‌های سطح سیستم، دسترسی مدیر لازم است: {0}" -f $taskSummary)
                } else {
                    Add-Report ("پس از آزمایش مجدد، این اصلاح تکمیلی لازم شد: {0}" -f $taskSummary)
                }
                Add-Report 'اگر پنجرهٔ کنترل حساب کاربری (UAC) نمایش داده شد، برای اجازهٔ اصلاح، Yes را انتخاب کنید.'
                Set-UiStatus -Text 'در انتظار تأیید دسترسی مدیر (UAC)…' -Detail ("برای: " + $taskSummary) -Kind 'Info' -Progress 64
                $admin = Invoke-AdminBatch -Tasks $newTasks
                $anyAdminRun = $true
                foreach ($t in $newTasks) { [void]$attempted.Add([string]$t) }
                if ($admin.Canceled) {
                    Add-Report 'دسترسی مدیر لغو شد؛ اصلاحات سطح سیستم انجام نشد.' 'WARN'
                    $adminCanceled = $true
                    break
                }
                if ($admin.Error) {
                    Add-Report ("خطا در بخش اصلاح عمیق: " + $admin.Error) 'WARN'
                    $adminFailed = $true
                }
                $resList = @($admin.Results)
                foreach ($res in $resList) {
                    $status = [string]$res.Status
                    Write-Log ("Admin result: task={0} status={1} message={2}" -f $res.Task, $status, $res.Message)
                    if ($status -eq 'ok') {
                        $anyAdminFix = $true
                        Add-Report ([string]$res.Message)
                    } elseif ($status -eq 'failed') {
                        $adminFailed = $true
                        Add-Report ([string]$res.Message) 'WARN'
                    }
                }
                if ($resList.Count -eq 0 -and -not $admin.Error) {
                    Add-Report 'بخش اصلاح عمیق نتیجه‌ای برنگرداند؛ وضعیت دوباره آزمایش می‌شود.' 'WARN'
                }

                Set-UiStatus -Text 'در حال آزمایش مجدد اتصال…' -Detail 'بررسی نتیجهٔ اصلاحات سطح سیستم' -Kind 'Info' -Progress 82
                Start-Sleep -Milliseconds 650
                Reset-ListenerSnapshot
                $snap = Get-ConnectivitySnapshot
                $directOk = [bool]$snap.Direct.Ok
                $systemOk = [bool]$snap.System.Ok
                $dnsOk = [bool]$snap.Dns.Ok
                Write-ConnectivityReport -Snapshot $snap -Heading 'نتیجهٔ آزمایش مجدد پس از اصلاحات سطح سیستم:'
                try { Set-UiChecks -Direct $directOk -System $systemOk -Dns $dnsOk } catch { }
            }
        }

        $remaining = @(Get-PendingAdminTasks -DirectOk $directOk -DnsOk $dnsOk -SystemOk $systemOk)
        $hasRemaining = ($remaining.Count -gt 0)
        $remSummary = ''
        if ($hasRemaining) { $remSummary = Get-AdminTaskPersianSummary -Tasks @($remaining | ForEach-Object { [string]$_ }) }

        $windowsFix = ($windowsChanged -or $anyAdminFix)
        $anyFix = ($windowsFix -or $openCodeChanged)
        $activeVpnExpected = $false
        try { $activeVpnExpected = Test-ActiveVpnExpected } catch { }

        $exitCode = 1
        $finalKind = 'Warn'
        $finalBadge = ''
        if ($systemOk -and $dnsOk -and -not $hasRemaining) {
            $exitCode = 0
            $finalKind = 'Ok'
            if ($script:DryRun) {
                if ($changedUser -or $openCodeWouldChange) {
                    $title = 'حالت آزمایشی: تنظیم خرابی پیدا شد که باید اصلاح شود'
                    $detail = 'در حالت آزمایشی هیچ تغییری اعمال نشد؛ برای اصلاح، ابزار را بدون حالت آزمایشی اجرا کنید.'
                    $finalKind = 'Warn'
                    $finalBadge = 'نیاز به اصلاح'
                } else {
                    $title = 'وضعیت اینترنت سالم است (حالت آزمایشی)'
                    $detail = 'هیچ جامانده‌ای نیاز به اصلاح ندارد و اتصال از مسیر تنظیمات سیستم برقرار است.'
                }
            } elseif ($anyFix) {
                if ($windowsFix) {
                    $title = 'مشکل اینترنت برطرف شد'
                    $detail = 'تنظیمات خراب پاک‌سازی شد و اتصال اینترنت از مسیر سیستم دوباره برقرار است.'
                } else {
                    $title = 'تنظیمات پروکسی OpenCode اصلاح شد'
                    $detail = 'پروکسی جامانده یا ناهماهنگ OpenCode با اتصال فعلی هماهنگ شد و اتصال اینترنت از مسیر سیستم برقرار است.'
                }
            } else {
                $title = 'اینترنت سالم است'
                $detail = 'هیچ تنظیم خرابی پیدا نشد؛ اتصال اینترنت از مسیر سیستم برقرار است.'
            }
        } elseif ($systemOk -and -not $dnsOk -and -not $hasRemaining) {
            $exitCode = 1
            $finalKind = 'Warn'
            $title = 'اینترنت برقرار است، اما حل نام دامنه (DNS) مشکل دارد'
            $detail = 'اتصال از مسیر سیستم سالم است ولی آزمایش DNS ناموفق بود. اتصال شبکه را بررسی کنید یا ابزار را دوباره اجرا کنید.'
        } elseif ($systemOk -and $hasRemaining) {
            $exitCode = 1
            $finalKind = 'Warn'
            if ($script:DryRun) {
                $title = 'اتصال سالم است، اما جامانده‌هایی نیازمند اصلاح عمیق هستند'
                $detail = ("حالت آزمایشی: {0}. برای اصلاح، ابزار را بدون حالت آزمایشی اجرا کنید." -f $remSummary)
            } else {
                $title = 'اینترنت برقرار است، اما جامانده‌هایی اصلاح نشدند'
                $detail = ("جامانده‌های باقی‌مانده: {0}. ابزار را دوباره اجرا کنید و پنجرهٔ UAC را تأیید کنید." -f $remSummary)
            }
        } elseif ($hasRemaining) {
            $exitCode = 1
            $finalKind = 'Error'
            if ($script:DryRun) {
                $title = 'حالت آزمایشی: اینترنت از مسیر سیستم برقرار نیست'
                $detail = ("این جامانده‌ها نیازمند اصلاح عمیق هستند: {0}." -f $remSummary)
            } elseif ($adminCanceled -or $adminFailed) {
                $title = 'اصلاح کامل نشد؛ دسترسی مدیر یا بررسی لازم است'
                $detail = ("اینترنت هنوز از مسیر سیستم برقرار نیست. جامانده‌های باقی‌مانده: {0}. ابزار را دوباره اجرا کنید و UAC را تأیید کنید." -f $remSummary)
            } else {
                $title = 'برخی جامانده‌های سطح سیستم اصلاح نشدند'
                $detail = ("اینترنت هنوز از مسیر سیستم برقرار نیست. موارد باقی‌مانده: {0}. ابزار را دوباره اجرا کنید." -f $remSummary)
            }
        } else {
            $exitCode = 1
            $finalKind = 'Error'
            if ($directOk -and -not $systemOk) {
                $title = 'اتصال مستقیم سالم است، اما مسیر تنظیمات سیستم مشکل دارد'
                if ($activeVpnExpected) {
                    $detail = 'یک VPN یا پروکسی فعال تشخیص داده شد و طبق قاعدهٔ ایمنی تغییر نکرد؛ اما عبور اینترنت از آن ناموفق است. در برنامهٔ VPN اتصال را قطع/وصل کنید یا سرور دیگری انتخاب کنید.'
                } else {
                    $detail = 'یک تنظیم پروکسی یا PAC فعال (خارج از جامانده‌های محلی) باقی مانده که ابزار برای ایمنی تغییرش نداد و اتصال از آن مسیر ناموفق است. اگر از آن استفاده نمی‌کنید، آن را در تنظیمات پروکسی ویندوز خاموش کنید.'
                }
            } else {
                $title = 'اتصال اینترنت برقرار نیست'
                if ($activeVpnExpected) {
                    $detail = 'یک اتصال VPN فعال تشخیص داده شد و تغییر داده نشد، ولی اینترنت از آن مسیر هم برقرار نیست. اتصال VPN را قطع/وصل کنید یا سرور دیگری انتخاب کنید.'
                } elseif (-not $dnsOk) {
                    $detail = 'حل نام دامنه (DNS) و اتصال مستقیم ناموفق است و جاماندهٔ شناخته‌شده‌ای پیدا نشد. اتصال Wi-Fi/کابل، روتر یا سرویس اینترنت را بررسی کنید.'
                } else {
                    $detail = 'DNS سالم است ولی اتصال به اینترنت برقرار نیست و جاماندهٔ شناخته‌شده‌ای پیدا نشد. اتصال شبکه، روتر یا محدودیت شبکه را بررسی کنید.'
                }
            }
        }

        Add-Report ("نتیجهٔ نهایی: {0}" -f $title)
        Add-Report ([string]$detail)
        Set-UiStatus -Text $title -Detail $detail -Kind $finalKind -Progress 100 -Badge $finalBadge
        Write-Log ("FINAL: exit={0} title={1} directOk={2} systemOk={3} dnsOk={4} changedUser={5} adminFix={6} remaining={7} opencode={8}" -f $exitCode, $title, $directOk, $systemOk, $dnsOk, $changedUser, $anyAdminFix, ($remaining -join ','), $openCodeStatus)

        $summary = [PSCustomObject]@{
            ExitCode        = $exitCode
            Title           = $title
            Detail          = $detail
            DirectOk        = $directOk
            SystemOk        = $systemOk
            DnsOk           = $dnsOk
            ChangedUser     = $changedUser
            AdminFix        = $anyAdminFix
            OpenCodeStatus  = $openCodeStatus
            OpenCodeChanged = $openCodeChanged
            RemainingTasks  = @($remaining)
            DryRun          = [bool]$script:DryRun
        }
    } catch {
        $errText = $_.Exception.Message
        Write-Log ("FATAL in workflow: {0}" -f $errText) 'WARN'
        try { Add-Report ("خطای غیرمنتظره در اجرای ابزار: " + $errText) 'WARN' } catch { }
        try { Set-UiStatus -Text 'خطای غیرمنتظره' -Detail $errText -Kind 'Error' -Progress 0 } catch { }
        $summary = [PSCustomObject]@{
            ExitCode        = 2
            Title           = 'خطای غیرمنتظره'
            Detail          = $errText
            DirectOk        = $false
            SystemOk        = $false
            DnsOk           = $false
            ChangedUser     = $false
            AdminFix        = $false
            OpenCodeStatus  = 'error'
            OpenCodeChanged = $false
            RemainingTasks  = @()
            DryRun          = [bool]$script:DryRun
        }
    } finally {
        $script:Busy = $false
        try { Set-UiBusy -BusyValue $false } catch { }
        Write-Log '================ RUN END ================'
    }
    $script:LastSummary = $summary
    return $summary
}
