@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\SettingSync" /v "SyncPolicy" /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\SettingSync\Groups\Personalization" /v "Enabled" /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\SettingSync\Groups\BrowserSettings" /v "Enabled" /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\SettingSync\Groups\Credentials" /v "Enabled" /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\SettingSync\Groups\Language" /v "Enabled" /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\SettingSync\Groups\Accessibility" /v "Enabled" /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\SettingSync\Groups\Windows" /v "Enabled" /f > nul 2>&1
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\Messaging" /v "AllowMessageSync" /f > nul 2>&1
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v "AllowCrossDeviceClipboard" /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration" /v "IsResumeAllowed" /f > nul 2>&1
reg query "HKLM\SOFTWARE\Microsoft\PolicyManager\default\Connectivity\DisableCrossDeviceResume" > nul 2>&1 && reg add "HKLM\SOFTWARE\Microsoft\PolicyManager\default\Connectivity\DisableCrossDeviceResume" /v "value" /t REG_DWORD /d 0 /f > nul 2>&1
for /f "usebackq delims=" %%S in (`powershell -C "Get-LocalUser | ? {$_.SID.Value -like 'S-1-5-21-*'} | %% {$_.SID.Value}"`) do (
    reg delete "HKLM\SOFTWARE\Microsoft\PolicyManager\current\%%S\Connectivity" /v "DisableCrossDeviceResume" /f > nul 2>&1
    reg delete "HKLM\SOFTWARE\Microsoft\PolicyManager\current\%%S\Connectivity" /v "DisableCrossDeviceResume_ProviderSet" /f > nul 2>&1
)
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Edge" /v "SyncDisabled" /f > nul 2>&1
reg delete "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\mobsync.exe" /v "Debugger" /f > nul 2>&1

sc config OneSyncSvc start= auto > nul 2>&1
net start OneSyncSvc > nul 2>&1

echo Syncing has been enabled.
pause
exit /b 0