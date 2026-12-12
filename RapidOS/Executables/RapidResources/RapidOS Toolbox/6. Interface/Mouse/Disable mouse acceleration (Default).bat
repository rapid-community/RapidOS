@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

set "BuildNumber="
for /f "tokens=3" %%A in ('reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuild 2^>nul') do set "BuildNumber=%%A"
if not defined BuildNumber set "BuildNumber=0"

reg add "HKCU\Control Panel\Mouse" /v MouseSpeed /t REG_SZ /d 0 /f > nul 2>&1
reg add "HKCU\Control Panel\Mouse" /v MouseThreshold1 /t REG_SZ /d 0 /f > nul 2>&1
reg add "HKCU\Control Panel\Mouse" /v MouseThreshold2 /t REG_SZ /d 0 /f > nul 2>&1
if %BuildNumber% geq 22000 (
    reg add "HKCU\Control Panel\Mouse" /v RawMouseThrottleDuration /t REG_DWORD /d 20 /f > nul 2>&1
)

echo Done.
pause
exit /b 0