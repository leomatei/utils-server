Write-Output "Starting Ollama"
Start-Job -ScriptBlock { ollama start }

Write-Output "Checking for Docker Compose..."
if (-not (Get-Command docker-compose -ErrorAction SilentlyContinue)) {
    Write-Error "Docker Compose is not installed. Please install Docker Desktop."
    exit 1
}

Write-Output "Pulling and starting containers..."
docker compose up -d

Write-Output " Server started. Access via http://localhost:8080"
