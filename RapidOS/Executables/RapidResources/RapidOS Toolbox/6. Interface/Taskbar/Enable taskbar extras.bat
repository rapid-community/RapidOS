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

if %BuildNumber% geq 22000 (
    reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings" /v TaskbarEndTask /f > nul 2>&1
    reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Chat" /v ChatIcon /f > nul 2>&1
    reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarMn /f > nul 2>&1
) else (
    reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Search" /v SearchboxTaskbarMode /f > nul 2>&1
)
reg delete "HKCU\SOFTWARE\Policies\Microsoft\Windows\Explorer" /v HidePeopleBar /f > nul 2>&1
reg delete "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" /v HideSCAMeetNow /f > nul 2>&1
reg delete "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" /v HideSCAMeetNow /f > nul 2>&1

echo Done.
pause
exit /b 0