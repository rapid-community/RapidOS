@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting\Consent" /v "DefaultConsent" /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting" /v "CorporateWERServer" /t REG_SZ /d "127.0.0.1" /f >nul 2>&1

echo Windows Error Reporting has been disabled.
pause
exit /b 0