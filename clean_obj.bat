@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\clean_obj.ps1" -Apply
exit /b %errorlevel%
