@echo off
setlocal
set "ENGINE=D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe"
if defined GODOT_EXE set "ENGINE=%GODOT_EXE%"
if exist "%ENGINE%" (
  start "" "%ENGINE%" --path "%~dp0."
  exit /b 0
)
where godot.exe >nul 2>&1
if not errorlevel 1 (
  start "" godot.exe --path "%~dp0."
  exit /b 0
)
echo Set GODOT_EXE to your Godot 4.5+ executable or import project.godot.
pause
exit /b 1
