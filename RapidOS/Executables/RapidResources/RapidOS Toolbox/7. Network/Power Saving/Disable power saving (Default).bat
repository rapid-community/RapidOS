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
$reg = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4D36E972-E325-11CE-BFC1-08002BE10318}'
$backup = "$env:SystemRoot\RapidScripts\Adapters.json"
$laptop = Test-Laptop
$targets = @()

foreach ($adapter in (gci $reg -EA 0 | ? {$_.PSChildName -match '^\d{4}$'})) {
    $path = "$reg\$($adapter.PSChildName)"
    $dev = (Get-ItemProperty -Path $path -EA 0).MatchingDeviceId
    if ([string]::IsNullOrWhiteSpace($dev) -or !$dev.StartsWith('PCI\', 'OrdinalIgnoreCase')) {continue}
    if ($dev -match 'VEN_([0-9A-F]{4})') {
        $id = $Matches[1].ToUpper()
        if ($id -in '8086', '10EC', '15B3', '11AB') {
            $targets += @{Path = $path; Id = $id}
        }
    }
}

if (!$targets.Count) {
    Write-Host 'No supported PCI network adapters found.' -F Yellow
    pause
    exit 0
}

Export-RegState -Path @($targets | % {$_.Path}) -JsonPath $backup

foreach ($item in $targets) {
    $path = $item.Path
    $cfg = @{
        '*DeviceSleepOnDisconnect' = 0; '*EEE' = 0; 'EEELinkAdvertisement' = 0
    }
    $str = @{'EnableGreenEthernet' = '0'}

    switch ($item.Id) {
        '8086' {
            $cfg += @{
                '*WakeOnMagicPacket' = 0; '*WakeOnPattern' = 0; 'EnablePME' = 0; 'WakeOnLink' = 0;
                'DMACoalescing' = 0; 'WakeFromS5' = 0; 'WakeOn' = 0; 'SleepWhileWaiting' = 0;
                'EnablePHYFlexibleSpeed' = 0; 'EnablePHYWakeUp' = 0; 'EnableD0PHYFlexibleSpeed' = 0;
                'EnableSavePowerNow' = 0; 'SipsEnabled' = 0; 'WakeOnFastStartup' = 0;
                'EnableD3ColdInS0' = 0; '*SSIdleTimeout' = 0; 'SSIdleTimeoutMS' = 0;
                'LatencyToleranceReporting' = 0
            }
            if (!$laptop) {
                $cfg += @{
                    'DynamicLTR' = 0; '*ModernStandbyWoLMagicPacket' = 0; '*SelectiveSuspend' = 0;
                    'EnableModernStandby' = 0; 'EnablePowerManagement' = 0;
                    'ForceWakeFromMagicPacketOnModernStandby' = 0; 'EnableDisconnectedStandby' = 0;
                    '*EnableDynamicPowerGating' = 0; '*NicAutoPowerSaver' = 0; 'AutoPowerSaveModeEnabled' = 0
                }
            }
        }
        '10EC' {
            $cfg += @{
                '*WakeOnMagicPacket' = 0; '*WakeOnPattern' = 0; '*SSIdleTimeout' = 0;
                '*SSIdleTimeoutScreenOff' = 0; 'CLKREQ' = 0; 'EEEPlus' = 0; 'PnPCapabilities' = 24
            }
            $str += @{
                'S5WakeOnLan' = '0'; 'WolShutdownLinkSpeed' = '2'; 'AdvancedEEE' = '0';
                'GPPSW' = '0'; 'GigaLite' = '0'
            }
            if (!$laptop) {
                $cfg += @{
                    'DynamicLTR' = 0; '*IdleRestriction' = 1; '*SelectiveSuspend' = 0;
                    '*ModernStandbyWoLMagicPacket' = 0; 'ASPM' = 0; 'EnableAspm' = 0
                }
                $str += @{'PowerSavingMode' = '0'; 'PowerDownPll' = '0'}
            }
        }
        '15B3' {
            $cfg += @{
                '*SelectiveSuspend' = 0; '*NicAutoPowerSaver' = 0;
                'WakeOnPattern' = 0; 'WakeOnMagicPacket' = 0
            }
        }
        '11AB' {
            $cfg += @{
                '*NicAutoPowerSaver' = 0; 'WakeFromPowerOff' = 0; 'WakeOnLink' = 0;
                'WakeOnPing' = 0; 'WakeOnPattern' = 0; 'WakeOnMagicPacket' = 0
            }
        }
    }

    foreach ($entry in $cfg.GetEnumerator()) {
        if ($entry.Key.StartsWith('*')) {Edit-Registry -Path $path -Name $entry.Key -Value ([string]$entry.Value)}
        else {Edit-Registry -Path $path -Name $entry.Key -Type DWord -Value $entry.Value}
    }
    foreach ($entry in $str.GetEnumerator()) {
        Edit-Registry -Path $path -Name $entry.Key -Value $entry.Value
    }
}

Write-Host 'Done.'
pause
exit 0