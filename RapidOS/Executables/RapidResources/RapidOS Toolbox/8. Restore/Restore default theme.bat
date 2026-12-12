@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

powershell -EP Bypass -File "%SystemRoot%\RapidScripts\Playbook\Shell.ps1" -Theme "%SystemRoot%\resources\themes\aero.theme" -Wallpaper "%SystemRoot%\web\wallpaper\Windows\img0.jpg"
echo Default Windows theme restored.
pause
exit /b