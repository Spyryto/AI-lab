@echo off
setlocal DisableDelayedExpansion
rem Leave install and parse the whole block before replacing this batch file.
cd /d "%USERPROFILE%" || exit /b 1
(
    node "%~dp0runner.js" update
    if errorlevel 1 (
        pause
        exit /b 1
    )
    pause
    exit /b 0
)
