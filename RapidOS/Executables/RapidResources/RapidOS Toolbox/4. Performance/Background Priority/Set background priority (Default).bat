@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

for %%s in (MoUsoCoreWorker PhoneExperienceHost SearchProtocolHost SearchIndexer) do (
    reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\%%s.exe\PerfOptions" /v CpuPriorityClass /t REG_DWORD /d 5 /f > nul 2>&1
)
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\spoolsv.exe\PerfOptions" /v CpuPriorityClass /t REG_DWORD /d 1 /f > nul 2>&1

echo Done.
pause
exit /b