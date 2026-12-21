@echo off
REM One-click launcher: first run sets up .venv, then starts Neo4j (if any),
REM Streamlit, and opens the browser.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-app.ps1" %*
if errorlevel 1 pause
