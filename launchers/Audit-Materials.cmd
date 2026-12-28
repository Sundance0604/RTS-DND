@echo off
setlocal
call "%~dp0lib\Find-PowerShell.cmd" || exit /b 1
"%PS7%" -NoProfile -NonInteractive -File "%~dp0..\godot_warcraft3\tools\equipment\Audit-Materials.ps1" %*
set "RESULT=%ERRORLEVEL%"
if /i not "%~1"=="-Quiet" pause
exit /b %RESULT%
