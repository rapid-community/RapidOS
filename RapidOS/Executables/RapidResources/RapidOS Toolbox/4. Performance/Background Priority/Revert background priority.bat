@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

for %%s in (MoUsoCoreWorker PhoneExperienceHost SearchProtocolHost SearchIndexer spoolsv) do (
    reg delete "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\%%s.exe\PerfOptions" /v CpuPriorityClass /f > nul 2>&1
)

echo Done.
pause
exit /b