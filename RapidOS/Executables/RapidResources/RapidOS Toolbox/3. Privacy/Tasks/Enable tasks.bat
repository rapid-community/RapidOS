@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

powershell -c "$lines=Get-Content -LiteralPath $env:script; $idx=$lines.IndexOf(':PS'); iex ($lines[($idx+1)..($lines.Length-1)] -join [Environment]::NewLine)"
exit /b

:PS
$svc = [Activator]::CreateInstance([Type]::GetTypeFromProgID('Schedule.Service'))
$svc.Connect()
$root = $svc.GetFolder('\')

$tasks = [ordered]@{
    '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator' = $true
    '\Microsoft\Windows\Customer Experience Improvement Program\KernelCeipTask' = $true
    '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip' = $true
    '\Microsoft\Windows\Customer Experience Improvement Program\BthSQM' = $true
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser' = $true
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser Exp' = $true
    '\Microsoft\Windows\Application Experience\MareBackup' = $true
    '\Microsoft\Windows\Application Experience\ProgramDataUpdater' = $true
    '\Microsoft\Windows\Application Experience\StartupAppTask' = $true
    '\Microsoft\Windows\Application Experience\AitAgent' = $true
    '\Microsoft\Windows\Application Experience\PcaPatchDbTask' = $true
    '\Microsoft\Windows\Application Experience\PcaWallpaperAppDetect' = $true
    '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector' = $true
    '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticResolver' = $false
    '\Microsoft\Windows\Autochk\Proxy' = $true
    '\Microsoft\Windows\Feedback\Siuf\DmClient' = $true
    '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload' = $true
    '\Microsoft\Windows\Windows Error Reporting\QueueReporting' = $true
    '\Microsoft\Windows\Device Information\Device' = $true
    '\Microsoft\Windows\Device Information\Device User' = $true
}

foreach ($entry in $tasks.GetEnumerator()) {
    try {
        $task = $root.GetTask($entry.Key)
        $task.Enabled = $entry.Value
    } catch {
        if ($_.Exception.GetBaseException().HResult -notin -2147024894, -2147024893) {
            Write-Warning "$($entry.Key) failed."
        }
    }
}

Write-Host 'Done.'
pause
exit 0