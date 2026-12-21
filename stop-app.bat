@echo off
REM Stop Streamlit (port 8501) and, if installed, Neo4j.
REM Portable: finds Neo4j next to this folder or in the usual install spots.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$conns = Get-NetTCPConnection -LocalPort 8501 -State Listen -ErrorAction SilentlyContinue;" ^
  "if ($conns) { $conns | Select-Object -ExpandProperty OwningProcess -Unique | ForEach-Object { Write-Host ('Stopping Streamlit PID ' + $_); Stop-Process -Id $_ -Force -ErrorAction SilentlyContinue } }" ^
  "else { Write-Host 'Streamlit is not running.' }"

set "NEO4J_BAT="
if defined NEO4J_HOME if exist "%NEO4J_HOME%\stop-neo4j.bat" set "NEO4J_BAT=%NEO4J_HOME%\stop-neo4j.bat"
if not defined NEO4J_BAT if exist "%USERPROFILE%\neo4j\stop-neo4j.bat" set "NEO4J_BAT=%USERPROFILE%\neo4j\stop-neo4j.bat"
if not defined NEO4J_BAT if exist "%~dp0neo4j\stop-neo4j.bat" set "NEO4J_BAT=%~dp0neo4j\stop-neo4j.bat"
if not defined NEO4J_BAT if exist "C:\neo4j\stop-neo4j.bat" set "NEO4J_BAT=C:\neo4j\stop-neo4j.bat"

if defined NEO4J_BAT (
    call "%NEO4J_BAT%"
) else (
    echo Neo4j launcher not found - nothing to stop.
)
echo.
pause
