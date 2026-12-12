@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

powershell -C "if (!(Test-Internet)) {exit 1}" > nul 2>&1
if errorlevel 1 (
    echo Internet connection required.
    pause
    exit /b 1
)

echo This installation method is not developed by RapidOS. It is sourced from the following repository:
echo https://github.com/NelloKudo/Apple-Mobile-Drivers-Installer/
pause

powershell -C "iex (Invoke-RestMethod -Uri 'https://raw.githubusercontent.com/NelloKudo/Apple-Mobile-Drivers-Installer/main/AppleDrivInstaller.ps1')"
pause
exit /b