@echo off
set "PS7=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not exist "%PS7%" for /f "delims=" %%P in ('where.exe pwsh.exe 2^>nul') do set "PS7=%%P"
if not exist "%PS7%" for /f "delims=" %%P in ('powershell.exe -NoProfile -Command "(Get-AppxPackage 'OpenAI.CodexPrimaryRuntime*').InstallLocation"') do set "PS7=%%P\dependencies\native\powershell\pwsh.exe"
if not exist "%PS7%" (
  echo PowerShell 7.4 or newer required.
  exit /b 1
)
exit /b 0
