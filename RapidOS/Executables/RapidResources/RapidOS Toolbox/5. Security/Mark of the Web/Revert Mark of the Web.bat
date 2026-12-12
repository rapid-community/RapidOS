@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Attachments" /v SaveZoneInformation /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Associations" /v LowRiskFileTypes /f > nul 2>&1
echo Done.
pause
exit /b 0