param([string]$Python)

# One-time setup: find a Python 3.12+ interpreter, create .venv, install deps.
# Portable: everything is relative to this script's folder.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

function Probe-Python {
    param([string]$Exe, [string[]]$Pre = @())
    try {
        # No embedded double quotes here: PowerShell strips them when passing
        # arguments to native executables.
        $out = & $Exe @($Pre + @('-c', 'import sys;print(sys.version.split()[0])')) 2>$null
        if ($LASTEXITCODE -ne 0) { return $null }
        $text = (@($out) | Select-Object -Last 1)
        if (-not $text) { return $null }
        $text = "$text".Trim()
        if ($text -notmatch '^(\d+)\.(\d+)') { return $null }
        return [pscustomobject]@{ Exe = $Exe; Pre = $Pre; Version = "$($Matches[1]).$($Matches[2])" }
    } catch {
        return $null
    }
}

function Find-Python {
    $candidates = @()

    if ($Python) {
        $candidates += [pscustomobject]@{ Exe = $Python; Pre = @() }
    }
    foreach ($v in @('3.13', '3.12', '3')) {
        $candidates += [pscustomobject]@{ Exe = 'py'; Pre = @("-$v") }
    }
    $candidates += [pscustomobject]@{ Exe = 'python'; Pre = @() }
    $candidates += [pscustomobject]@{ Exe = 'python3'; Pre = @() }
    if ($env:CONDA_PREFIX) {
        $candidates += [pscustomobject]@{ Exe = (Join-Path $env:CONDA_PREFIX 'python.exe'); Pre = @() }
    }

    $patterns = @(
        "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe",
        "$env:ProgramFiles\Python3*\python.exe",
        "${env:ProgramFiles(x86)}\Python3*\python.exe",
        'C:\Python3*\python.exe',
        "$env:USERPROFILE\anaconda3\python.exe",
        "$env:USERPROFILE\miniconda3\python.exe",
        'C:\ProgramData\Anaconda3\python.exe',
        'C:\ProgramData\miniconda3\python.exe',
        'D:\anaconda3\python.exe',
        'D:\miniconda3\python.exe'
    )
    foreach ($p in $patterns) {
        Get-ChildItem $p -ErrorAction SilentlyContinue |
            ForEach-Object { $candidates += [pscustomobject]@{ Exe = $_.FullName; Pre = @() } }
    }

    $found = @()
    foreach ($c in $candidates) {
        $r = Probe-Python -Exe $c.Exe -Pre $c.Pre
        if (-not $r) { continue }
        $parts = $r.Version.Split('.')
        if ([int]$parts[0] -eq 3 -and [int]$parts[1] -ge 12) { $found += $r }
    }
    return ($found | Sort-Object { [version]$_.Version } -Descending | Select-Object -First 1)
}

try {
    $best = Find-Python
    if (-not $best) {
        Write-Host 'ERROR: Python 3.12 or newer was not found.'
        Write-Host ''
        Write-Host 'Install it from https://www.python.org/downloads/ and tick'
        Write-Host '"Add python.exe to PATH" during the installation.'
        Write-Host ''
        Write-Host 'If Python is installed in an unusual place, run:'
        Write-Host '    setup.bat -Python "C:\full\path\to\python.exe"'
        exit 1
    }

    Write-Host "Using Python $($best.Version): $($best.Exe) $($best.Pre -join ' ')"
    Write-Host ''

    $venvDir = Join-Path $PSScriptRoot '.venv'
    $venvPy  = Join-Path $venvDir 'Scripts\python.exe'

    if (Test-Path $venvPy) {
        & $venvPy -c "import sys" 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Host 'The existing .venv is broken - recreating it.'
            Remove-Item $venvDir -Recurse -Force
        }
    }

    if (-not (Test-Path $venvPy)) {
        Write-Host 'Creating the virtual environment (.venv) ...'
        & $best.Exe @($best.Pre + @('-m', 'venv', $venvDir))
        if ($LASTEXITCODE -ne 0) { throw 'Could not create the virtual environment.' }
    }

    Write-Host 'Installing dependencies (this can take a few minutes) ...'
    & $venvPy -m pip install --disable-pip-version-check -U pip
    if ($LASTEXITCODE -ne 0) { throw 'Could not upgrade pip.' }

    & $venvPy -m pip install --disable-pip-version-check -r (Join-Path $PSScriptRoot 'requirements.txt')
    if ($LASTEXITCODE -ne 0) { throw 'Could not install requirements.txt (check your internet connection).' }

    Write-Host ''
    Write-Host 'Checking the installation ...'
    & $venvPy -c "import streamlit, neo4j, pyvis, pandas, dotenv, arxiv, ollama; print('All dependencies imported successfully.')"
    if ($LASTEXITCODE -ne 0) { throw 'Dependency check failed.' }

    Write-Host ''
    Write-Host 'Setup complete.'
    Write-Host 'Next: double-click start-app.bat (or run: .\.venv\Scripts\python.exe -m streamlit run app.py)'
    exit 0
} catch {
    Write-Host ''
    Write-Host ('ERROR: ' + $_.Exception.Message)
    exit 1
}
