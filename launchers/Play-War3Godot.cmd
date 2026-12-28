@echo off
setlocal
set "ROOT=%~dp0..\.research"
set "APP=%ROOT%\godot_warcraft3\apps\game"
set "ENGINE=D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe"
if defined GODOT_EXE set "ENGINE=%GODOT_EXE%"
if not exist "%ENGINE%" (
  echo Set GODOT_EXE to the Godot 4.7.2 .NET executable.
  pause
  exit /b 1
)
if not exist "%APP%\project.godot" (
  echo Local game project not found in %APP%.
  pause
  exit /b 1
)
if not exist "%ROOT%\wc\indexes\*.json" (
  echo No validated game cache. Run the local import first.
  pause
  exit /b 1
)
set "APPDATA=%ROOT%\checks\appdata"
set "LOCALAPPDATA=%ROOT%\checks\local"
set "DOTNET_CLI_HOME=%ROOT%\checks\dotnet"
cd /d "%APP%" || exit /b 1
start "" "%ENGINE%" --path "%APP%" --windowed --resolution 1280x720 --log-file "%ROOT%\checks\play.log" -- --asset-import-cache "%ROOT%\wc"
exit /b 0
