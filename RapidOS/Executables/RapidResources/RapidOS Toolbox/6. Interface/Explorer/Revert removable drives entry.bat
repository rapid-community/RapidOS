@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

rem The playbook deletes this key. Stock Windows keeps it with an unnamed REG_SZ
rem whose data is the display name, not the GUID
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\DelegateFolders\{F5FB2C77-0E2F-4A16-A381-3E560C68BC83}" /ve /t REG_SZ /d "Removable Drives" /f > nul 2>&1

echo The removable drives group is shown again.
pause
exit /b 0