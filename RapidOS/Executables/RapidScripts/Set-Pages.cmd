@echo off
setlocal

:: ========================================================================================= ::
:: This script manages the visibility of settings pages in Windows 10 and 11.                ::
:: It allows adding or removing specific pages to the "SettingsPageVisibility" registry key. ::
::                                                                                           ::
:: Available options:                                                                        ::
::   -add     : Add a page to SettingsPageVisibility                                         ::
::   -remove  : Remove a page from SettingsPageVisibility                                    ::
:: ========================================================================================= ::

set "___args="%~f0" %*"
fltmc > nul 2>&1 || (
    powershell -c "Start-Process -Verb RunAs -FilePath 'cmd' -ArgumentList """/c $env:___args"""" 2> nul || (
        echo You must run this script as admin.
        if "%*"=="" pause
        exit /b 1
    )
    exit /b
)

if "%~1"=="" (
    echo.
    echo Usage:
    echo ---------
    echo   Set-Pages.cmd [-add] [-remove]
    echo.
    echo   -add         : Hides a specified page in the Settings app
    echo   -remove      : Makes a previously hidden page visible again
    echo.
    echo   Example:
    echo   ---------
    echo   Set-Pages.cmd -add home
    echo   Set-Pages.cmd -remove privacy
    echo.
    exit /b 1
) else if /i "%~1" neq "-add" if /i "%~1" neq "-remove" (
    echo Error: Invalid argument "%~1"
    echo.
    echo Usage:
    echo ---------
    echo   Set-Pages.cmd [-add] [-remove]
    echo.
    echo   -add         : Hides a specified page in the Settings app
    echo   -remove      : Makes a previously hidden page visible again
    echo.
    echo   Example:
    echo   ---------
    echo   Set-Pages.cmd -add home
    echo   Set-Pages.cmd -remove privacy
    echo.
    exit /b 1
)

if "%~2"=="" exit /b 1

set "___pageKey=HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"
set ___currentPages=

(for /f "usebackq tokens=3*" %%a in (`reg query "%___pageKey%" /v "SettingsPageVisibility"`) do (set "___currentPages=%%a%%b")) > nul 2>&1
if defined ___currentPages set "___currentPages=%___currentPages: =%"

if /i "%~1"=="-add" (
    if "%~2"=="" (
        echo.
    ) else (
        call :addPage "%~2"
        if errorlevel 1 exit /b 1
    )
)
if /i "%~1"=="-remove" (
    if "%~2"=="" (
        echo.
    ) else (
        call :removePage "%~2"
        if errorlevel 1 exit /b 1
    )
)
if not "%~1"=="-add" if not "%~1"=="-remove" (
    echo.
)

taskkill /f /im SystemSettings.exe > nul 2>&1

goto :eof

:addPage
    echo Adding %~1...
    set "___action=add"
    goto :editPage

:removePage
    echo Removing %~1...
    if not defined ___currentPages exit /b 0
    set "___action=remove"

:editPage
    setlocal EnableDelayedExpansion
    set "___mode=hide"
    set "___pages="
    for /f "tokens=1* delims=:" %%a in ("%___currentPages%") do (
        set "___mode=%%a"
        set "___pages=%%b"
    )
    if /i not "!___mode!"=="hide" if /i not "!___mode!"=="showonly" (
        echo Failed: Invalid SettingsPageVisibility prefix.
        exit /b 1
    )
    set "___append=1"
    if /i "!___action!"=="remove" set "___append="
    if /i "!___mode!"=="showonly" (
        if defined ___append (set "___append=") else set "___append=1"
    )
    set "___newPages="
    set "___found="
    if defined ___pages for %%a in (%___pages:;= %) do (
        if /i "%%a"=="%~1" (set "___found=1") else (
            if defined ___newPages (set "___newPages=!___newPages!;%%a") else set "___newPages=%%a"
        )
    )
    if defined ___append (
        if defined ___found exit /b 0
        if defined ___newPages (set "___newPages=!___newPages!;%~1") else set "___newPages=%~1"
    ) else if not defined ___found exit /b 0
    if /i "!___mode!"=="hide" if not defined ___newPages (
        reg delete "%___pageKey%" /v "SettingsPageVisibility" /f > nul
        if errorlevel 1 (echo Failed & exit /b 1)
        echo Successful
        exit /b 0
    )
    reg add "%___pageKey%" /v "SettingsPageVisibility" /t REG_SZ /d "!___mode!:!___newPages!" /f > nul
    if errorlevel 1 (echo Failed & exit /b 1)
    echo Successful
    exit /b 0