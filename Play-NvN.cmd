@echo off
setlocal
if not exist "%~dp0NvnArena\Play-Arena.cmd" (
    echo Missing NvnArena\Play-Arena.cmd
    exit /b 1
)
"%~dp0NvnArena\Play-Arena.cmd" %*
