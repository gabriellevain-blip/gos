@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0GOS-Control.ps1" %*
exit /b %errorlevel%
