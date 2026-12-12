@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

setx POWERSHELL_TELEMETRY_OPTOUT 1 >nul 2>&1
setx DOTNET_CLI_TELEMETRY_OPTOUT 1 >nul 2>&1

echo CLI telemetry has been disabled.
pause
exit /b 0