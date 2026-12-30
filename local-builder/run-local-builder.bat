@echo off
setlocal
set "SCRIPT_DIR=%~dp0"

if /I "%~1"=="--console" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%local-builder.ps1" -VerboseConsole
    exit /b %ERRORLEVEL%
)

wscript.exe //B //NoLogo "%SCRIPT_DIR%launch-hidden.vbs"
exit /b 0
