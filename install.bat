@echo off
setlocal DisableDelayedExpansion
echo Termina eventuali task e chiudi la sidebar AI-lab in tutte le finestre di Firefox.
choice /C SN /N /M "Confermi che la sidebar e' chiusa? [S/N] "
if not "%errorlevel%"=="1" exit /b 1
node "%~dp0runner.js" install --sidebar-closed %*
set "result=%errorlevel%"
pause
exit /b %result%
