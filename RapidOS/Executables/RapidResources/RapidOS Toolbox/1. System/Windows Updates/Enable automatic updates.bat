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
$exe = 'Windows10UpgraderApp', 'setupprep', 'Windows10Upgrade', 'WindowsUpdateElevatedInstaller',
       'WindowsUpdateBox', 'Windows11InstallationAssistant', 'SetupHost', 'wuauclt',
       'MoUsoCoreWorker', 'sedlauncher', 'sedsvc', 'updateassistant', 'usoclient'

foreach ($item in $exe) {
    Edit-Registry -Path "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$item.exe" -Name 'Debugger' -Remove
}

$regPath = 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
foreach ($val in 'PauseFeatureUpdatesStartTime', 'PauseFeatureUpdatesEndTime', 'PauseQualityUpdatesStartTime', 'PauseQualityUpdatesEndTime', 'PauseUpdatesStartTime', 'PauseUpdatesExpiryTime') {
    Edit-Registry -Path $regPath -Name $val -Remove
}

& "$env:SystemRoot\RapidScripts\Set-Pages.cmd" -remove windowsupdate *>$null

Write-Host "Automatic Updates have been enabled."
pause
exit 0