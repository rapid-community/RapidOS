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

echo This script hides the Recommendations section on the Windows 11 Start menu.
echo Note: On non-Home editions it sets IsEducationEnvironment=1, which marks the device as an Education policy context.
echo.
echo Still want to proceed?
pause

if %BuildNumber% GEQ 22000 (
    reg add "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Education" /v IsEducationEnvironment /t REG_DWORD /d 1 /f > nul 2>&1
    reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" /v HideRecommendedSection /t REG_DWORD /d 1 /f > nul 2>&1
    reg add "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Start" /v HideRecommendedSection /t REG_DWORD /d 1 /f > nul 2>&1
    reg add "HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Start" /v HideRecommendedSection_ProviderSet /t REG_DWORD /d 1 /f > nul 2>&1
) else (
    echo Windows 11 is required to run this script.
    pause
    exit /b 1
)

echo Start menu recommendations have been disabled.
pause
exit /b 0