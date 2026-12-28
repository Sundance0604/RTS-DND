@echo off
setlocal
call "%~dp0lib\Find-PowerShell.cmd" || exit /b 1
set "OPT="
if /i "%~1"=="--force" set "OPT=-Force"
"%PS7%" -NoProfile -NonInteractive -File "%~dp0..\godot_warcraft3\tools\equipment\Import-Preview.ps1" %OPT%
set "RESULT=%ERRORLEVEL%"
if /i not "%~1"=="--quiet" pause
exit /b %RESULT%
