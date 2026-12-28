@echo off
setlocal
set "ROOT=%~dp0godot_warcraft3-copy"
set "APP=%ROOT%\apps\game"
set "ENGINE=D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe"
if defined GODOT_EXE set "ENGINE=%GODOT_EXE%"
if not exist "%ENGINE%" (
  echo Set GODOT_EXE to your Godot .NET executable.
  pause
  exit /b 1
)
if not exist "%APP%\project.godot" goto missing
if not exist "%ROOT%\.local\motion\ashe.res" goto missing
cd /d "%APP%" || exit /b 1
start "" "%ENGINE%" --path "%APP%" --windowed --resolution 1440x810 --log-file "%ROOT%\.local\motion\ashe-play.log" res://motion/preview.tscn -- --ashe
exit /b 0
:missing
echo Ashe preview files are missing in godot_warcraft3-copy.
pause
exit /b 1
