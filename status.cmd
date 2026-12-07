@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0checkin.ps1" -StatusOnly
endlocal
