@echo off
setlocal
set "script=%~f0"

>nul fltmc || (
    powershell -c "Start-Process -FilePath $env:script -Verb RunAs"
    exit /b
)

setlocal enabledelayedexpansion
set "BuildNumber="
for /f "tokens=3" %%A in ('reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuild 2^>nul') do set "BuildNumber=%%A"
if not defined BuildNumber set "BuildNumber=0"

set "edgeInstalled=0"
if exist "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe" (
    set edgeInstalled=1
)

set "webviewInstalled=0"
for /d %%a in ("%ProgramFiles(x86)%\Microsoft\EdgeWebView\Application\*") do (
    if exist "%%a\msedgewebview2.exe" (
        set webviewInstalled=1
    )
)

set "webexperienceInstalled=1"
if %BuildNumber% geq 22000 (
    set "webexperienceInstalled=0"
    powershell -C "if (Get-AppxPackage -AllUsers *WebExperience*) {exit 1}"
    if errorlevel 1 set webexperienceInstalled=1
)

set "enableFeeds=1"
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds" /v EnableFeeds 2>nul | find "0x0" > nul && set enableFeeds=0

set "shellFeedsTaskbarViewMode=0"
reg query "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Feeds" /v ShellFeedsTaskbarViewMode 2>nul | find "0x0" > nul && set shellFeedsTaskbarViewMode=1
reg query "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Feeds" /v ShellFeedsTaskbarViewMode > nul 2>&1 || set shellFeedsTaskbarViewMode=1

set "taskbarDa=1"
if %BuildNumber% geq 22000 (
    reg query "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarDa 2>nul | find "0x0" > nul && set taskbarDa=0
)

set "allowNewsAndInterests=1"
reg query "HKLM\SOFTWARE\Policies\Microsoft\Dsh" /v AllowNewsAndInterests 2>nul | find "0x0" > nul && set allowNewsAndInterests=0

echo Checking installations:
if "%edgeInstalled%"=="1" (echo Microsoft Edge: INSTALLED) else (echo Microsoft Edge: NOT INSTALLED)
if "%webviewInstalled%"=="1" (echo Edge WebView2: INSTALLED) else (echo Edge WebView2: NOT INSTALLED)
if %BuildNumber% geq 22000 (
    if "%webexperienceInstalled%"=="1" (echo Widgets app: INSTALLED) else (echo Widgets app: NOT INSTALLED)
)

echo.
echo Checking registry settings:
if "%enableFeeds%"=="1" (echo EnableFeeds: ENABLED) else (echo EnableFeeds: DISABLED)
if "%shellFeedsTaskbarViewMode%"=="1" (echo ShellFeedsTaskbarViewMode: ENABLED) else (echo ShellFeedsTaskbarViewMode: DISABLED)
if %BuildNumber% geq 22000 (
    if "%taskbarDa%"=="1" (echo TaskbarDa: ENABLED) else (echo TaskbarDa: DISABLED)
)
if "%allowNewsAndInterests%"=="1" (echo AllowNewsAndInterests: ENABLED) else (echo AllowNewsAndInterests: DISABLED)

if "%webviewInstalled%"=="1" if "%webexperienceInstalled%"=="1" (
    if "%enableFeeds%"=="1" if "%shellFeedsTaskbarViewMode%"=="1" if "%taskbarDa%"=="1" if "%allowNewsAndInterests%"=="1" (
        echo.
        echo All components and registry settings are enabled and installed.
        pause
        exit /b 0
    )
)

echo.
choice /c YN /m "Install components and enable settings"
if errorlevel 2 goto :cancelled
if errorlevel 1 goto :install

:cancelled
echo Configuration cancelled by user.
pause
exit /b 0

:install
    set "widgetsFailed=0"
    if %webviewInstalled%==0 (
        powershell -C "if (!(Test-Internet)) {exit 1}" > nul 2>&1
        if errorlevel 1 (
            echo Internet connection required.
            pause
            exit /b 1
        )

        echo Downloading Edge WebView...
        curl.exe -fLs "https://go.microsoft.com/fwlink/p/?LinkId=2124703" -o "%TEMP%\webview2_installer.exe"

        if not errorlevel 1 if exist "%TEMP%\webview2_installer.exe" (
            echo Installing Edge WebView...
            "%TEMP%\webview2_installer.exe" /silent /install
            if errorlevel 1 (
                echo Installation failed with error code !errorlevel!
                set "widgetsFailed=1"
            ) else (
                echo Installed Edge WebView.
            )
            del /f /q "%TEMP%\webview2_installer.exe" >nul 2>&1
        ) else (
            echo Error: Download failed, installer not found.
            set "widgetsFailed=1"
        )
    )

    if %BuildNumber% geq 22000 if %webexperienceInstalled%==0 (
        powershell -C "if (!(Test-Internet)) {exit 1}" > nul 2>&1
        if errorlevel 1 (
            echo Internet connection required.
            pause
            exit /b 1
        )
        echo Installing Widgets app...
        winget install -e --id 9MSSGKG348SP -s msstore --silent --force --accept-source-agreements --accept-package-agreements > nul 2>&1
        if errorlevel 1 (
            echo Warning: winget installation of Widgets app failed.
            set "widgetsFailed=1"
        ) else (
            for /f "tokens=*" %%i in ('powershell -C "Get-AppxPackage -AllUsers *WebExperience* | %% {$_.InstallLocation}"') do (
                powershell -C "Add-AppxPackage -DisableDevelopmentMode -Register '%%~i\AppXManifest.xml'"
            )
        )
    )

    reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds" /v "EnableFeeds" /f > nul 2>&1
    if %shellFeedsTaskbarViewMode%==0 (
        reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Feeds" /v "ShellFeedsTaskbarViewMode" /t REG_DWORD /d 0 /f > nul 2>&1
    )
    if %BuildNumber% geq 22000 if %taskbarDa%==0 (
        reg add "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v "TaskbarDa" /t REG_DWORD /d 1 /f > nul 2>&1
    )
    reg delete "HKLM\SOFTWARE\Policies\Microsoft\Dsh" /v "AllowNewsAndInterests" /f > nul 2>&1

    if "%widgetsFailed%"=="1" (
        echo Widget registry settings restored, but one or more components failed to install.
        pause
        exit /b 1
    )
    echo All components and settings have been restored.

pause
exit /b 0