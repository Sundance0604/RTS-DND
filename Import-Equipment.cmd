@echo off
setlocal
set "PS7=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not exist "%PS7%" set "PS7=%ProgramFiles%\WindowsApps\OpenAI.CodexPrimaryRuntime.v26-1221-1159-0_26.1221.1159.0_x64__3k8sg7r9htsxt\dependencies\native\powershell\pwsh.exe"
if not exist "%PS7%" for /f "delims=" %%P in ('where.exe pwsh.exe 2^>nul') do set "PS7=%%P"
if not exist "%PS7%" for /f "delims=" %%P in ('powershell.exe -NoProfile -Command "(Get-AppxPackage 'OpenAI.CodexPrimaryRuntime*').InstallLocation"') do set "PS7=%%P\dependencies\native\powershell\pwsh.exe"
if not exist "%PS7%" (
  echo PowerShell 7.4 or newer required. Existing cached equipment remains available.
  exit /b 1
)
set "OPT="
if /i "%~1"=="--force" set "OPT=-Force"
"%PS7%" -NoProfile -NonInteractive -File "%~dp0godot_warcraft3\Import-Preview.ps1" %OPT%
set "RESULT=%ERRORLEVEL%"
if /i not "%~1"=="--quiet" pause
exit /b %RESULT%
