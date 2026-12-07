@echo off
setlocal
rem Add one account: prompts for a name and that account's sk- token.
rem HOWTOCODE (R) launcher - the real logic lives in checkin.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0checkin.ps1" -Add "" %*
endlocal
