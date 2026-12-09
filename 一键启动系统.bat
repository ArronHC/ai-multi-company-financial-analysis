@echo off
chcp 65001 >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start_system.ps1"
if errorlevel 1 (
    echo.
    echo [ERROR] Startup failed. Please check the messages above.
    pause
)
