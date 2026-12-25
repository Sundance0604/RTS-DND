@echo off
setlocal
set "ROOT=%~dp0godot_warcraft3"
set "APP=%ROOT%\apps\game"
set "ENGINE=D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe"
if defined GODOT_EXE set "ENGINE=%GODOT_EXE%"
if not exist "%ENGINE%" (
  echo Set GODOT_EXE to the Godot 4.7.2 .NET executable.
  pause
  exit /b 1
)
if not defined RTSDND_ART_INDEX set "RTSDND_ART_INDEX=%ROOT%\.local\encounter\index.json"
if not exist "%RTSDND_ART_INDEX%" (
  echo Missing local art. Run godot_warcraft3\Build-Encounter.ps1 first.
  pause
  exit /b 1
)
cd /d "%APP%" || exit /b 1
start "" "%ENGINE%" --path "%APP%" --windowed --resolution 1280x720 --log-file "%ROOT%\.local\play.log" -- --classic
exit /b 0
