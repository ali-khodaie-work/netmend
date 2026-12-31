# Non-admin repairs: stale WinINET proxy, dead PAC, stale connection blobs, user proxy env, orphan V2RayN cores

function Fix-TopLevelProxy {
    $s = Get-ProxySettings -Scope 'User'
    $changed = $false
    $dry = [bool]$script:DryRun

    $pacDead = $false
    if (-not [string]::IsNullOrWhiteSpace($s.AutoConfigURL)) {
        $pacDead = Test-DeadLocalPac -PacUrl $s.AutoConfigURL
    }

    $proxyDead = $false
    $proxyInfo = $null
    $hasProxyString = -not [string]::IsNullOrWhiteSpace($s.ProxyServer)
    if ($hasProxyString) {
        $proxyInfo = Get-DeadLoopbackProxyInfo -ProxyString $s.ProxyServer
        if ($proxyInfo -and $proxyInfo.Applicable -and -not $proxyInfo.AnyLive) { $proxyDead = $true }
    }

    $hasPac = -not [string]::IsNullOrWhiteSpace($s.AutoConfigURL)
    $proxyEmptyBroken = ($s.ProxyEnable -eq 1 -and -not $hasProxyString -and (-not $hasPac -or $pacDead))

    if ($pacDead) {
        if ($dry) { Add-Report ("تنظیم PAC سیستم به یک آدرس محلیِ از کار افتاده اشاره می‌کند ({0})؛ در حالت آزمایشی پاک نشد." -f $s.AutoConfigURL) }
        else { Add-Report ("تنظیم PAC سیستم به یک آدرس محلیِ از کار افتاده اشاره می‌کرد ({0})؛ پاک شد." -f $s.AutoConfigURL) }
        Write-Log "Clearing dead local AutoConfigURL: $($s.AutoConfigURL) dryRun=$dry"
        if (-not $dry) {
            Ensure-Backup
            Set-InetValue -Name 'AutoConfigURL' -Value '' -Kind String -Scope 'User'
        }
        $changed = $true
    }

    if ($proxyDead) {
        $deadText = $proxyInfo.DeadText
        if ($s.ProxyEnable -eq 1) {
            if ($dry) { Add-Report ("پروکسی سیستم روی {0} تنظیم شده ولی هیچ سرویسی روی آن Listen نمی‌کند؛ در حالت آزمایشی غیرفعال نشد." -f $deadText) }
            else { Add-Report ("پروکسی سیستم روی {0} تنظیم شده بود ولی هیچ سرویسی روی آن Listen نمی‌کرد؛ غیرفعال شد." -f $deadText) }
            Write-Log ("Clearing dead system proxy (ProxyEnable=1): {0} dryRun={1}" -f $deadText, $dry)
            if (-not $dry) {
                Ensure-Backup
                Set-InetValue -Name 'ProxyEnable' -Value 0 -Kind DWord -Scope 'User'
                Set-InetValue -Name 'ProxyServer' -Value '' -Kind String -Scope 'User'
            }
        } else {
            if ($dry) { Add-Report ("مقدار پروکسی مردهٔ {0} در تنظیمات وجود دارد؛ در حالت آزمایشی پاک نشد." -f $deadText) }
            else { Add-Report ("مقدار پروکسی مردهٔ {0} از تنظیمات پاک شد." -f $deadText) }
            Write-Log ("Clearing dormant dead ProxyServer value: {0} dryRun={1}" -f $deadText, $dry)
            if (-not $dry) {
                Ensure-Backup
                Set-InetValue -Name 'ProxyServer' -Value '' -Kind String -Scope 'User'
            }
        }
        $changed = $true
    }
    elseif ($proxyEmptyBroken) {
        if ($dry) { Add-Report 'پروکسی سیستم فعال بود ولی آدرس معتبری نداشت؛ در حالت آزمایشی غیرفعال نشد.' }
        else { Add-Report 'پروکسی سیستم فعال بود ولی آدرس معتبری نداشت؛ غیرفعال شد.' }
        Write-Log "Disabling ProxyEnable with empty proxy address dryRun=$dry"
        if (-not $dry) {
            Ensure-Backup
            Set-InetValue -Name 'ProxyEnable' -Value 0 -Kind DWord -Scope 'User'
        }
        $changed = $true
    }

    return $changed
}

function Repair-ConnectionBlobs {
    $changed = $false
    $dry = [bool]$script:DryRun
    foreach ($blob in @(Get-ConnectionsValues -Scope 'User')) {
        $parsed = ConvertFrom-ConnectionBlob -Bytes $blob.Bytes
        if (-not $parsed) { continue }

        $reasons = @()
        $deadProxy = $false
        $deadPac = $false
        $emptyProxyFlag = (($parsed.Flags -band 2) -ne 0 -and [string]::IsNullOrWhiteSpace($parsed.Proxy))
        $emptyPacFlag = (($parsed.Flags -band 4) -ne 0 -and [string]::IsNullOrWhiteSpace($parsed.Pac))

        if (-not [string]::IsNullOrWhiteSpace($parsed.Proxy)) {
            $info = Get-DeadLoopbackProxyInfo -ProxyString $parsed.Proxy
            if ($info -and $info.Applicable -and -not $info.AnyLive) {
                $deadProxy = $true
                $reasons += ('پروکسی مردهٔ ' + $info.DeadText)
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($parsed.Pac) -and (Test-DeadLocalPac -PacUrl $parsed.Pac)) {
            $deadPac = $true
            $reasons += 'PAC محلیِ مرده'
        }
        if ($emptyProxyFlag) { $reasons += 'پروکسی فعال بدون آدرس' }
        if ($emptyPacFlag) { $reasons += 'PAC فعال بدون آدرس' }

        # A dead loopback value is stale even when its enable flag is currently off (e.g. Windscribe IKEv2, flags=0).
        if (-not ($deadProxy -or $deadPac -or $emptyProxyFlag -or $emptyPacFlag)) {
            continue
        }

        $newFlags = if (($parsed.Flags -band 8) -ne 0) { [uint32]9 } else { [uint32]1 }
        [byte[]]$newBytes = New-CleanConnectionBlob -Parsed $parsed -NewFlags $newFlags
        $check = ConvertFrom-ConnectionBlob -Bytes $newBytes
        if (-not $check -or -not [string]::IsNullOrEmpty($check.Proxy) -or -not [string]::IsNullOrEmpty($check.Pac)) {
            Write-Log ("Connection blob rebuild validation failed for '{0}'; skipped" -f $blob.Name) 'WARN'
            continue
        }

        $reasonText = ($reasons -join '، ')
        if ($dry) { Add-Report ("تنظیم پروکسی اتصال «{0}» خراب است ({1})؛ در حالت آزمایشی تغییر نکرد." -f $blob.Name, $reasonText) }
        else { Add-Report ("تنظیم پروکسی اتصال «{0}» خراب بود ({1})؛ تمیز شد." -f $blob.Name, $reasonText) }
        Write-Log ("Cleaning connection blob '{0}': flags=0x{1:X} proxy='{2}' pac='{3}' -> newFlags=0x{4:X} newLen={5} dryRun={6}" -f $blob.Name, $parsed.Flags, $parsed.Proxy, $parsed.Pac, $newFlags, $newBytes.Length, $dry)
        if (-not $dry) {
            Ensure-Backup
            Set-ConnectionBlob -Name $blob.Name -Bytes $newBytes -Scope 'User'
        }
        $changed = $true
    }
    return $changed
}

function Repair-ProxyEnv {
    param([string]$Scope = 'User')
    $changed = $false
    $dry = [bool]$script:DryRun
    foreach ($e in @(Get-ProxyEnvVars -Scope $Scope)) {
        $info = Get-DeadLoopbackProxyInfo -ProxyString $e.Value
        if ($info -and $info.Applicable -and -not $info.AnyLive) {
            if ($dry) { Add-Report ("متغیر محیطی {0} به پروکسی مردهٔ {1} اشاره می‌کند؛ در حالت آزمایشی حذف نشد." -f $e.Name, $info.DeadText) }
            else { Add-Report ("متغیر محیطی {0} به پروکسی مردهٔ {1} اشاره می‌کرد و حذف شد." -f $e.Name, $info.DeadText) }
            Write-Log ("Removing dead proxy env var {0} ({1}) value={2} dryRun={3}" -f $Scope, $e.Name, $e.Value, $dry)
            if (-not $dry) {
                Ensure-Backup
                Remove-ProxyEnvVar -Name $e.Name -Scope $Scope
            }
            $changed = $true
        }
    }
    return $changed
}

function Repair-OrphanV2RayCores {
    # Only cores that belong to a v2rayN installation and have no v2rayN.exe GUI are touched.
    if (Test-V2RayGuiRunning) { return $false }
    $changed = $false
    $dry = [bool]$script:DryRun
    foreach ($c in @(Get-V2RayCoreProcesses)) {
        if (Test-V2RayGuiRunning) { break }
        if ($dry) { Add-Report ("هستهٔ جاماندهٔ V2RayN پیدا شد ({0})؛ پنجرهٔ V2RayN باز نیست و در حالت آزمایشی بسته نشد." -f $c.Name) }
        else { Add-Report ("هستهٔ جاماندهٔ V2RayN بسته شد ({0})؛ پنجرهٔ V2RayN باز نبود." -f $c.Name) }
        Write-Log ("Stopping orphan V2RayN core {0} PID {1} root={2} dryRun={3}" -f $c.Name, $c.ProcessId, $c.Root, $dry)
        if (-not $dry) {
            try { Stop-Process -Id $c.ProcessId -Force -ErrorAction Stop }
            catch {
                Write-Log ("Failed to stop orphan core {0} PID {1}: {2}" -f $c.Name, $c.ProcessId, $_.Exception.Message) 'WARN'
                continue
            }
        }
        $changed = $true
    }
    if ($changed) {
        Reset-ListenerSnapshot
        if (-not $dry) {
            Start-Sleep -Milliseconds 400
            Reset-ListenerSnapshot
        }
    }
    return $changed
}
