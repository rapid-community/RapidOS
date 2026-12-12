@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

reg delete "HKCU\Control Panel\Desktop" /v JPEGImportQuality /f > nul 2>&1

echo Wallpaper import quality is back to the Windows default.
pause
exit /b 0