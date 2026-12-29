@echo off
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0BuildHelper\Build.ps1" -Menu %*
exit /b %errorlevel%
