@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

reg add "HKCU\Control Panel\Mouse" /v MouseSpeed /t REG_SZ /d 1 /f > nul 2>&1
reg add "HKCU\Control Panel\Mouse" /v MouseThreshold1 /t REG_SZ /d 6 /f > nul 2>&1
reg add "HKCU\Control Panel\Mouse" /v MouseThreshold2 /t REG_SZ /d 10 /f > nul 2>&1
reg delete "HKCU\Control Panel\Mouse" /v RawMouseThrottleDuration /f > nul 2>&1

echo Done.
pause
exit /b 0