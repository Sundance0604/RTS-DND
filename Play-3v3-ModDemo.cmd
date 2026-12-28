@echo off
setlocal
set "RTSDND_ART_INDEX=%~dp0.research\BG3-audit\trial\index.json"
if not exist "%RTSDND_ART_INDEX%" (
  echo Missing local trial pack in .research\BG3-audit\trial.
  pause
  exit /b 1
)
call "%~dp0Play-3v3.cmd"
