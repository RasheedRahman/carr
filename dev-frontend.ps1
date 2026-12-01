#!/usr/bin/env pwsh
# Dev frontend script — starts React locally
Write-Host "Starting Carr admin dashboard..." -ForegroundColor Cyan
Set-Location carr_admin_management

if (-not (Test-Path "node_modules")) {
    Write-Host "Installing frontend dependencies (npm install)..." -ForegroundColor Yellow
    npm install
}

npx vite --host --port 5173
