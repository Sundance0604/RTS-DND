@echo off
setlocal
set "RTSDND_SHOWCASE=1"
set "RTSDND_PAK_STAGE=1"
set "RTSDND_STAGE_SHELL=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not exist "%RTSDND_STAGE_SHELL%" for /f "delims=" %%P in ('where.exe pwsh.exe 2^>nul') do set "RTSDND_STAGE_SHELL=%%P"
if not exist "%RTSDND_STAGE_SHELL%" for /f "delims=" %%P in ('powershell.exe -NoProfile -Command "(Get-AppxPackage 'OpenAI.CodexPrimaryRuntime*').InstallLocation"') do set "RTSDND_STAGE_SHELL=%%P\dependencies\native\powershell\pwsh.exe"
call "%~dp0Play-NvN.cmd"
exit /b %ERRORLEVEL%
