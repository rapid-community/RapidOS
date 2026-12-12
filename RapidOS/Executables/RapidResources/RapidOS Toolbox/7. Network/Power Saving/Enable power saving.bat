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
$backup = "$env:SystemRoot\RapidScripts\Adapters.json"
$reg = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4D36E972-E325-11CE-BFC1-08002BE10318}'
$keys = @(
    'ULPMode', 'EEE', 'EEELinkAdvertisement', 'AdvancedEEE', 'EnableGreenEthernet',
    'EeePhyEnable', 'uAPSDSupport', 'EnablePowerManagement', 'EnableSavePowerNow',
    'bLowPowerEnable', 'PowerSaveMode', 'PowerSavingMode', 'SavePowerNowEnabled',
    'AutoPowerSaveModeEnabled', 'NicAutoPowerSaver', 'SelectiveSuspend',
    'DeviceSleepOnDisconnect', 'WakeOnMagicPacket', 'WakeOnPattern', 'EnablePME',
    'WakeOnLink', 'DMACoalescing', 'WakeFromS5', 'WakeOn', 'SleepWhileWaiting',
    'EnablePHYFlexibleSpeed', 'EnablePHYWakeUp', 'EnableD0PHYFlexibleSpeed',
    'SipsEnabled', 'WakeOnFastStartup', 'EnableD3ColdInS0', 'SSIdleTimeout',
    'SSIdleTimeoutMS', 'SSIdleTimeoutScreenOff', 'LatencyToleranceReporting',
    'DynamicLTR', 'ModernStandbyWoLMagicPacket', 'EnableModernStandby',
    'ForceWakeFromMagicPacketOnModernStandby', 'EnableDisconnectedStandby',
    'EnableDynamicPowerGating', 'IdleRestriction', 'CLKREQ', 'EEEPlus',
    'S5WakeOnLan', 'WolShutdownLinkSpeed', 'GPPSW', 'GigaLite', 'ASPM',
    'EnableAspm', 'PowerDownPll', 'WakeFromPowerOff', 'WakeOnPing'
)

while ($true) {
    cls
    Write-Host 'Network Adapter Power Saving Restore' -F Yellow
    Write-Host
    Write-Host '[1] Restore Windows / driver defaults'
    Write-Host '[2] Restore pre-RapidOS state from backup'
    Write-Host '[Q] Quit'
    Write-Host

    $choice = (Read-Host -Prompt 'Select an option').Trim().ToUpperInvariant()

    switch ($choice) {
        '1' {
            foreach ($name in $keys) {
                Get-NetAdapter -Physical -EA 0 | Get-NetAdapterAdvancedProperty -EA 0 | ? {$_.RegistryKeyword.TrimStart('*') -eq $name} | Reset-NetAdapterAdvancedProperty -EA 0
            }
            foreach ($adapter in (gci $reg -EA 0 | ? {$_.PSChildName -match '^\d{4}$'})) {
                $path = "$reg\$($adapter.PSChildName)"
                if ($null -ne (Get-ItemProperty -Path $path -Name 'PnPCapabilities' -EA 0).PnPCapabilities) {
                    Edit-Registry -Path $path -Name 'PnPCapabilities' -Remove
                }
            }
            Write-Host 'Done.'
            pause
            exit 0
        }
        '2' {
            Write-Host ''
            Write-Warning 'Backup restore overwrites saved adapter settings with the pre-RapidOS state.'
            if ((Read-Host -Prompt 'Proceed with backup restore? [Y/N]').Trim().ToUpperInvariant() -ne 'Y') {
                continue
            }
            if (!(Test-Path $backup)) {
                Write-Host "Backup not found: $backup" -F Red
                pause
                exit 1
            }
            Import-RegState -JsonPath $backup
            Write-Host 'Done.'
            pause
            exit 0
        }
        'Q' {exit 0}
        default {
            Write-Host 'Invalid choice.' -F Red
            pause
        }
    }
}