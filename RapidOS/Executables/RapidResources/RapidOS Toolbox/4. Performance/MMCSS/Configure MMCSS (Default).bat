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
$mmcss = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
Export-RegState -Path $mmcss -JsonPath "$env:SystemRoot\RapidScripts\MMCSS.json"
Edit-Registry -Path $mmcss -Name 'SystemResponsiveness' -Type DWord -Value 10

Edit-Registry -Path "$mmcss\Tasks\Audio" -Name 'Scheduling Category' -Value 'Medium'
Edit-Registry -Path "$mmcss\Tasks\Audio" -Name 'Priority' -Type DWord -Value 1
Edit-Registry -Path "$mmcss\Tasks\Audio" -Name 'Priority When Yielded' -Type DWord -Value 1

Edit-Registry -Path "$mmcss\Tasks\Pro Audio" -Name 'Scheduling Category' -Value 'Medium'
Edit-Registry -Path "$mmcss\Tasks\Pro Audio" -Name 'Priority' -Type DWord -Value 1
Edit-Registry -Path "$mmcss\Tasks\Pro Audio" -Name 'Priority When Yielded' -Type DWord -Value 1

Edit-Registry -Path "$mmcss\Tasks\Playback" -Name 'Scheduling Category' -Value 'Medium'
Edit-Registry -Path "$mmcss\Tasks\Playback" -Name 'Priority' -Type DWord -Value 1
Edit-Registry -Path "$mmcss\Tasks\Playback" -Name 'Priority When Yielded' -Type DWord -Value 1

Edit-Registry -Path "$mmcss\Tasks\Games" -Name 'Scheduling Category' -Value 'High'

if (!(Test-Laptop)) {
    Edit-Registry -Path $mmcss -Name 'NetworkThrottlingIndex' -Type DWord -Value 4294967295
    Edit-Registry -Path $mmcss -Name 'SchedulerPeriod' -Type DWord -Value 1000000
    Edit-Registry -Path $mmcss -Name 'LazyModeTimeout' -Type DWord -Value 25000
}

Write-Host 'Done.'
pause
exit 0