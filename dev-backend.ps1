#!/usr/bin/env pwsh
# Dev backend script — installs if needed, then starts API locally
Write-Host "Starting Carr backend..." -ForegroundColor Cyan

$env:MONGODB_URL = "mongodb://127.0.0.1:27017"
$env:MONGODB_DB = "carr_db"
$env:SECRET_KEY = "carr-secret-dev-key-2025"
$env:PYO3_USE_ABI3_FORWARD_COMPATIBILITY = "1"

if (-not (Get-Process -Name "mongod" -ErrorAction SilentlyContinue)) {
    Write-Host "MongoDB must be running on 127.0.0.1:27017" -ForegroundColor Yellow
}

Set-Location carr_backend

$hasUvicorn = $false
try {
    python3 -c "import uvicorn, httpx, websockets" 2>$null
    $hasUvicorn = ($LASTEXITCODE -eq 0)
} catch {
    $hasUvicorn = $false
}

if (-not $hasUvicorn) {
    Write-Host "Installing backend dependencies..." -ForegroundColor Yellow
    python3 -m pip install --break-system-packages -r requirements.txt
}

python3 -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
