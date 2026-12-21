@echo off
REM One-time setup: create .venv and install the dependencies.
REM Optional: setup.bat -Python "C:\full\path\to\python.exe"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
if errorlevel 1 (
    echo.
    echo Setup failed. Read the messages above.
    pause
    exit /b 1
)
echo.
pause
