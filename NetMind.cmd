@echo off
rem Runs NetMind directly from this repository without installing.
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
start "" "%PS%" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0src\NetMind.ps1" %*
endlocal
