@echo off
setlocal
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Launch-WyrmCoil.ps1" %*
if errorlevel 1 (
    echo.
    pause
    exit /b 1
)
