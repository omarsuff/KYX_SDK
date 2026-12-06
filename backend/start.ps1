$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$venvPython = Join-Path $PSScriptRoot ".venv\Scripts\python.exe"
if (-not (Test-Path $venvPython)) {
    python -m venv .venv
} else {
    & $venvPython -m pip --version *>$null
    if ($LASTEXITCODE -ne 0) {
        Remove-Item -Recurse -Force .venv
        python -m venv .venv
    }
}

& $venvPython -m pip install -r requirements.txt -q
& $venvPython -m uvicorn main:app --reload --host 0.0.0.0 --port 8000