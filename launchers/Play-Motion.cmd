@echo off
setlocal
set "ROOT=%~dp0..\godot_warcraft3"
set "APP=%ROOT%\apps\game"
set "ENGINE=D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe"
if defined GODOT_EXE set "ENGINE=%GODOT_EXE%"
if not exist "%ENGINE%" (
  echo Set GODOT_EXE to your Godot .NET executable.
  pause
  exit /b 1
)
if not exist "%ROOT%\.local\motion\warrior.scn" goto missing
if not exist "%ROOT%\.local\motion\combat.res" goto missing
if exist "%ROOT%\.local\warrior-inbox\" call "%~dp0Import-Equipment.cmd" --quiet
cd /d "%APP%" || exit /b 1
set "MODE=--darius --soraka --akali --leona"
if /i "%~1"=="--soraka" set "MODE=--soraka --akali --leona"
if /i "%~1"=="--akali" set "MODE=--akali --leona"
if /i "%~1"=="--leona" set "MODE=--leona"
if /i "%~1"=="--faces" set "MODE=--faces"
if /i "%~1"=="--body" set "MODE=--body"
if /i "%~1"=="--armor" set "MODE=--armor"
start "" "%ENGINE%" --path "%APP%" --windowed --resolution 1440x810 --log-file "%ROOT%\.local\motion\play.log" res://motion/preview.tscn -- %MODE%
exit /b 0
:missing
echo Local animation data missing. Run godot_warcraft3\Build-Motion.ps1 first.
pause
exit /b 1
