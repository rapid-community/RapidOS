@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

powershell -EP Bypass -File "%SystemRoot%\RapidScripts\Playbook\Advertisements.ps1" -undo
pause
exit /b