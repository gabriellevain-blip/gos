@echo off
setlocal
set "GOS_CONTROL=%~dp0GOS-Control.ps1"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%GOS_CONTROL%" %*
exit /b %errorlevel%
