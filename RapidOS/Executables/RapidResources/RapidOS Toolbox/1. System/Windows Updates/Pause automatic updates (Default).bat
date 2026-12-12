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
& "$env:SystemRoot\RapidScripts\Set-Pages.cmd" -remove windowsupdate *>$null

$pause = (Get-Date).AddYears(10).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
$today = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
$regPath = 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'

Edit-Registry -Path $regPath -Name 'PauseFeatureUpdatesStartTime' -Value $today
Edit-Registry -Path $regPath -Name 'PauseFeatureUpdatesEndTime' -Value $pause
Edit-Registry -Path $regPath -Name 'PauseQualityUpdatesStartTime' -Value $today
Edit-Registry -Path $regPath -Name 'PauseQualityUpdatesEndTime' -Value $pause
Edit-Registry -Path $regPath -Name 'PauseUpdatesStartTime' -Value $today
Edit-Registry -Path $regPath -Name 'PauseUpdatesExpiryTime' -Value $pause

Write-Host "Automatic Updates have been paused."
pause
exit 0