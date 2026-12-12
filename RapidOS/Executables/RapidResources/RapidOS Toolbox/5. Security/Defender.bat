@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

set "ps1=%SystemRoot%\RapidScripts\Playbook\Defender.ps1"

if not exist "%ps1%" (
    curl.exe -fLs --create-dirs "https://raw.githubusercontent.com/rapid-community/RapidOS/main/RapidOS/Executables/Defender.ps1" -o "%ps1%"
    if errorlevel 1 (
        echo Failed to download Defender.ps1.
        del /f /q "%ps1%" >nul 2>&1
        pause
        exit /b 1
    )
)

if not exist "%ps1%" (
    echo Defender.ps1 not found.
    pause
    exit /b 1
)

powershell.exe -EP Bypass -File "%ps1%"
set "rc=%errorlevel%"
if not "%rc%"=="0" (
    echo Defender configuration failed with exit code %rc%.
    pause
    exit /b %rc%
)

exit /b 0