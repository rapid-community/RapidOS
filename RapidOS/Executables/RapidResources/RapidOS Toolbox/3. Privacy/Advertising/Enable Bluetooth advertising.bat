@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

reg delete "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Bluetooth" /v AllowAdvertising /f > nul 2>&1

echo Done.
pause
exit /b 0