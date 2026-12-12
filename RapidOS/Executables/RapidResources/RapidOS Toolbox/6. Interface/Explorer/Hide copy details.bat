@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\OperationStatusManager" /v EnthusiastMode /f > nul 2>&1

echo File copy dialogs use the default detail level again.
pause
exit /b 0