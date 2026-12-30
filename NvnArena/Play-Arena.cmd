@echo off
setlocal
title NvN Arena - UE5
echo Starting NvN Arena...
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Play.ps1" %*
if errorlevel 1 (
    echo Launch failed. See the message above and Saved\Logs.
    if /i not "%~1"=="-Check" pause
    exit /b 1
)
exit /b 0
