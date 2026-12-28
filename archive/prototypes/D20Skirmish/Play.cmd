@echo off
setlocal
set "WC3=D:\game\war3\Warcraft III 1.30"
if not exist "%WC3%\Warcraft III.exe" (
  echo Warcraft III 1.30.4 was not found at "%WC3%".
  pause
  exit /b 1
)
if not exist "%~dp0D20Skirmish.w3x" (
  echo Keep D20Skirmish.w3x next to Play.cmd.
  pause
  exit /b 1
)
start "" /D "%WC3%" "%WC3%\Warcraft III.exe" -window -loadfile "%~dp0D20Skirmish.w3x"
