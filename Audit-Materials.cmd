@echo off
setlocal
set "PS7=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not exist "%PS7%" for /f "delims=" %%P in ('where.exe pwsh.exe 2^>nul') do set "PS7=%%P"
if not exist "%PS7%" for /f "delims=" %%P in ('powershell.exe -NoProfile -Command "(Get-AppxPackage 'OpenAI.CodexPrimaryRuntime*').InstallLocation"') do set "PS7=%%P\dependencies\native\powershell\pwsh.exe"
if not exist "%PS7%" (
  echo PowerShell 7.4 or newer required.
  pause
  exit /b 1
)
"%PS7%" -NoProfile -NonInteractive -File "%~dp0godot_warcraft3\Audit-Materials.ps1" %*
set "RESULT=%ERRORLEVEL%"
if /i not "%~1"=="-Quiet" pause
exit /b %RESULT%
