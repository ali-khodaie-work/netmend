# Non-admin cleanup helpers. Full proxy cleanup lives in Cleanup.ps1; this file keeps the
# process-level repair for orphan V2RayN cores that have no v2rayN.exe GUI.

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
            Start-Sleep -Milliseconds 300
            Reset-ListenerSnapshot
        }
    }
    return $changed
}
