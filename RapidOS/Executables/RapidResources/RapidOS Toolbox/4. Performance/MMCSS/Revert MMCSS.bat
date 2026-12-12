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
$backup = "$env:SystemRoot\RapidScripts\MMCSS.json"
$restored = $false
if (Test-Path $backup) {
    $raw = (Get-Content -LiteralPath $backup -Raw -Encoding UTF8 -EA 0)
    if ($raw -and $raw.Trim() -ne '{}') {
        Import-RegState -JsonPath $backup
        $restored = $true
        Write-Host 'MMCSS reverted from backup.'
    }
}

if (!$restored) {
    $mmcss = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    Edit-Registry -Path $mmcss -Name 'NetworkThrottlingIndex' -Type DWord -Value 10
    Edit-Registry -Path $mmcss -Name 'SystemResponsiveness' -Type DWord -Value 20
    Edit-Registry -Path $mmcss -Name 'SchedulerPeriod' -Remove
    Edit-Registry -Path $mmcss -Name 'LazyModeTimeout' -Remove

    Edit-Registry -Path "$mmcss\Tasks\Audio" -Name 'Scheduling Category' -Value 'Medium'
    Edit-Registry -Path "$mmcss\Tasks\Audio" -Name 'Priority' -Type DWord -Value 6
    Edit-Registry -Path "$mmcss\Tasks\Audio" -Name 'Priority When Yielded' -Remove

    Edit-Registry -Path "$mmcss\Tasks\Pro Audio" -Name 'Scheduling Category' -Value 'High'
    Edit-Registry -Path "$mmcss\Tasks\Pro Audio" -Name 'Priority' -Type DWord -Value 1
    Edit-Registry -Path "$mmcss\Tasks\Pro Audio" -Name 'Priority When Yielded' -Remove

    Edit-Registry -Path "$mmcss\Tasks\Playback" -Name 'Scheduling Category' -Value 'Medium'
    Edit-Registry -Path "$mmcss\Tasks\Playback" -Name 'Priority' -Type DWord -Value 3
    Edit-Registry -Path "$mmcss\Tasks\Playback" -Name 'Priority When Yielded' -Remove

    Edit-Registry -Path "$mmcss\Tasks\Games" -Name 'Scheduling Category' -Value 'Medium'
    Edit-Registry -Path "$mmcss\Tasks\Games" -Name 'Priority' -Type DWord -Value 2
    Write-Host 'MMCSS restored to Windows defaults.'
}

pause
exit 0