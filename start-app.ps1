param([switch]$Quiet, [switch]$NoBrowser)

$ErrorActionPreference = 'Stop'

# Portable: everything is resolved from the folder this script lives in, so the
# project can be copied to any path on any Windows machine.
$AppDir  = $PSScriptRoot
$PythonW = Join-Path $AppDir '.venv\Scripts\pythonw.exe'
$Python  = Join-Path $AppDir '.venv\Scripts\python.exe'

function Test-Port {
    param([int]$Port)
    $client = New-Object Net.Sockets.TcpClient
    try {
        $client.Connect('127.0.0.1', $Port)
        return $true
    } catch {
        return $false
    } finally {
        $client.Dispose()
    }
}

function Wait-Port {
    param([int]$Port, [int]$TimeoutSeconds = 120)
    for ($i = 0; $i -lt $TimeoutSeconds; $i += 2) {
        if (Test-Port -Port $Port) { return $true }
        Start-Sleep -Seconds 2
    }
    return $false
}

# Neo4j is optional. Look for a start-neo4j.bat in the usual places; if it is
# not there, the app still runs from the bundled snapshot.
function Find-Neo4jDir {
    $candidates = @(
        $env:NEO4J_HOME,
        (Join-Path $env:USERPROFILE 'neo4j'),
        (Join-Path $AppDir 'neo4j'),
        'C:\neo4j'
    )
    foreach ($dir in $candidates) {
        if ($dir -and (Test-Path (Join-Path $dir 'start-neo4j.bat'))) {
            return (Resolve-Path $dir).Path
        }
    }
    return $null
}

# ---------- 0. Sanity checks ----------
if (-not (Test-Path $PythonW)) {
    if ($Quiet) {
        Write-Host "ERROR: virtual environment not found: $PythonW"
        Write-Host 'Double-click setup.bat once to create it and install the dependencies.'
        exit 1
    }
    # First run: set everything up automatically, then continue.
    $SetupScript = Join-Path $AppDir 'setup.ps1'
    if (-not (Test-Path $SetupScript)) {
        Write-Host 'ERROR: .venv is missing and setup.ps1 was not found.'
        exit 1
    }
    Write-Host 'First run: setting up the virtual environment and dependencies.'
    Write-Host ''
    & $SetupScript
    if (-not (Test-Path $PythonW)) {
        Write-Host ''
        Write-Host 'Setup did not complete. See the messages above.'
        exit 1
    }
    Write-Host ''
}

# A .venv copied from another PC keeps absolute paths and does not work here.
& $Python -c "import streamlit" 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host 'ERROR: this .venv is broken (it was probably copied from another computer).'
    Write-Host 'Delete the .venv folder, then double-click start-app.bat again.'
    exit 1
}

if (-not (Test-Path (Join-Path $AppDir 'data\graph_export.json'))) {
    Write-Host 'WARNING: data/graph_export.json is missing. The app needs either a'
    Write-Host '         running Neo4j or that snapshot file. Run export_graph_json.py.'
}

# ---------- 1. Neo4j (optional) ----------
if (Test-Port -Port 7687) {
    Write-Host 'Neo4j already running on localhost:7687'
} else {
    $Neo4jDir = Find-Neo4jDir
    if ($Neo4jDir) {
        $Neo4jBat = Join-Path $Neo4jDir 'start-neo4j.bat'
        Write-Host "Neo4j is not running, starting it from $Neo4jBat ..."
        $windowStyle = if ($Quiet) { 'Hidden' } else { 'Minimized' }
        Start-Process -FilePath $Neo4jBat -WorkingDirectory $Neo4jDir -WindowStyle $windowStyle | Out-Null
        if (Wait-Port -Port 7687 -TimeoutSeconds 120) {
            Write-Host 'Neo4j is ready on localhost:7687'
        } else {
            Write-Host 'WARNING: Neo4j did not come up within 120s.'
            Write-Host "         Check the logs under $Neo4jDir\neo4j-community-*\logs\neo4j.log"
            Write-Host '         Continuing with the bundled snapshot instead.'
        }
    } else {
        Write-Host 'Neo4j not found on this machine - using the bundled snapshot'
        Write-Host 'data/graph_export.json (no database required).'
    }
}

# ---------- 2. Streamlit ----------
if (-not (Test-Port -Port 8501)) {
    Write-Host 'Starting Streamlit...'
    Start-Process -FilePath $PythonW `
        -ArgumentList @('-m', 'streamlit', 'run', 'app.py', '--server.headless', 'true', '--server.port', '8501') `
        -WorkingDirectory $AppDir -WindowStyle Hidden | Out-Null
    if (Wait-Port -Port 8501 -TimeoutSeconds 90) {
        Write-Host 'Streamlit is ready on http://localhost:8501'
    } else {
        Write-Host 'WARNING: Streamlit did not come up within 90s.'
        Write-Host '         Try running it in a console to see the error:'
        Write-Host "         $Python -m streamlit run app.py"
        exit 1
    }
} else {
    Write-Host 'Streamlit already running on http://localhost:8501'
}

# ---------- 3. Open browser ----------
if (-not $Quiet -and -not $NoBrowser) {
    Start-Process 'http://localhost:8501'
}
Write-Host 'Done.'
