Write-Host "Starting Carr LiveKit (dev) on ws://localhost:7880 ..."
Write-Host "API key: devkey / secret (built-in --dev mode)"
docker compose -f docker-compose.livekit.yml up
