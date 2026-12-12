@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" (
    echo This system is ARM64.
    echo.
    echo Fault Tolerant Heap does not exist on ARM64 systems.
) else (
    reg add "HKLM\SOFTWARE\Microsoft\FTH" /v Enabled /t REG_DWORD /d 0 /f > nul 2>&1
    reg delete "HKLM\SOFTWARE\Microsoft\FTH\State" /f > nul 2>&1
    echo Fault Tolerant Heap has been disabled.
)

pause
exit /b 0