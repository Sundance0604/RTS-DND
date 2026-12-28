@echo off
setlocal
set "RTSDND_SHOWCASE=1"
set "RTSDND_PAK_STAGE=1"
call "%~dp0lib\Find-PowerShell.cmd" || exit /b 1
set "RTSDND_STAGE_SHELL=%PS7%"
call "%~dp0..\Play-NvN.cmd"
exit /b %ERRORLEVEL%
