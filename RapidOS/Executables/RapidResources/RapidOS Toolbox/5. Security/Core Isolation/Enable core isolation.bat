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

reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard" /v EnableVirtualizationBasedSecurity /f > nul 2>&1
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard" /v HypervisorEnforcedCodeIntegrity /f > nul 2>&1

if %BuildNumber% GEQ 22000 (
    reg add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v EnableVirtualizationBasedSecurity /t REG_DWORD /d 1 /f > nul 2>&1
    reg add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" /v Enabled /t REG_DWORD /d 1 /f > nul 2>&1
    echo Core Isolation has been enabled. A reboot is required for VBS to start.
) else (
    reg delete "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v EnableVirtualizationBasedSecurity /f > nul 2>&1
    reg delete "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" /v Enabled /f > nul 2>&1
    echo Core Isolation overrides removed. Windows 10 defaults restored.
)
pause
exit /b 0