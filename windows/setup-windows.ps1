<#
.SYNOPSIS
    Installs Docker Desktop, Ollama, and pulls a small LLM for the local Open WebUI + Ollama stack.

.DESCRIPTION
    Uses winget. After Docker Desktop installs, you may need to start it from the Start menu once
    and complete any first-run wizard; this script waits for the engine to respond.

.PARAMETER Model
    Ollama model name to pull (default: tinyllama - small and quick to download).

.EXAMPLE
    .\windows\setup-windows.ps1
.EXAMPLE
    .\windows\setup-windows.ps1 -Model "llama3.2:1b"
#>
param(
    [string]$Model = "tinyllama"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$StartServerScript = Join-Path $PSScriptRoot "start-server.ps1"

function Refresh-Path {
    $machine = [System.Environment]::GetEnvironmentVariable("Path", "Machine")
    $user = [System.Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$machine;$user".Trim(";")
}

function Test-Command {
    param([string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Install-WingetIfMissing {
    if (Test-Command winget) { return }
    Write-Error @"
winget was not found. Install 'App Installer' from the Microsoft Store, or update Windows,
then run this script again.
"@
    exit 1
}

function Invoke-WingetInstall {
    param([Parameter(Mandatory)][string]$Id)
    winget install --id $Id -e --source winget `
        --accept-package-agreements --accept-source-agreements `
        --disable-interactivity
    # winget exits 0 for success; may be non-zero if already installed - continue
}

function Test-DockerEngineReady {
    # Docker prints API failures (e.g. 500 while Desktop / WSL engine is starting) to stderr.
    # With $ErrorActionPreference = 'Stop' that would terminate the setup script mid-wait loop.
    # Run via cmd so only the exit code is observed.
    cmd /c "docker info >nul 2>nul"
    return $LASTEXITCODE -eq 0
}

function Wait-DockerEngine {
    param(
        [int]$Attempts = 90,
        [int]$SecondsBetween = 10
    )
    for ($i = 0; $i -lt $Attempts; $i++) {
        Refresh-Path
        if (-not (Test-Command docker)) {
            Write-Host "Waiting for docker CLI (${i}/${Attempts})..."
            Start-Sleep -Seconds $SecondsBetween
            continue
        }
        if (Test-DockerEngineReady) {
            Write-Host "Docker engine is ready."
            return $true
        }
        Write-Host "Docker CLI ok; daemon not ready yet (${i}/${Attempts}). Open Docker Desktop and wait until it says it is running; a 500 on /info usually means it is still starting."
        Start-Sleep -Seconds $SecondsBetween
    }
    return $false
}

function Wait-OllamaCli {
    param([int]$Attempts = 36, [int]$SecondsBetween = 5)
    for ($i = 0; $i -lt $Attempts; $i++) {
        Refresh-Path
        if (Test-Command ollama) { return $true }
        Write-Host "Waiting for ollama in PATH (${i}/${Attempts})..."
        Start-Sleep -Seconds $SecondsBetween
    }
    return $false
}

Install-WingetIfMissing

# --- Docker Desktop ---
if (-not (Test-Command docker)) {
    Write-Host "Installing Docker Desktop (winget: Docker.DockerDesktop)..."
    Invoke-WingetInstall -Id "Docker.DockerDesktop"
    Refresh-Path
} else {
    Write-Host "Docker CLI already on PATH - skipping Docker Desktop install."
}

# --- Ollama ---
if (-not (Test-Command ollama)) {
    Write-Host "Installing Ollama (winget: Ollama.Ollama)..."
    Invoke-WingetInstall -Id "Ollama.Ollama"
    Refresh-Path
} else {
    Write-Host "Ollama already on PATH - skipping Ollama install."
}

if (-not (Wait-OllamaCli)) {
    Write-Error @"
ollama executable not found after install. Close this terminal, open a new PowerShell window,
ensure Ollama is installed, then run:

  ollama pull $Model

Or re-run this script.
"@
    exit 1
}

$engineReady = Wait-DockerEngine
if (-not $engineReady) {
    Write-Warning @"
Docker engine did not become ready in time. After Docker Desktop finishes its first launch,
run:

  docker compose up -d

from this repo. Pulling the model below does not require Docker.
"@
}

Write-Host "Pulling model '$Model' (first run downloads weights; may take a while)..."
& ollama pull $Model
if ($LASTEXITCODE -ne 0) {
    Write-Error "ollama pull failed. Check internet connection and model name (see https://ollama.com/library )."
    exit 1
}

Write-Host ""
Write-Host "Setup finished."
Write-Host ("  - Model: {0}" -f $Model)
if ($engineReady) {
    Write-Host ('  - Next: run {0} - then http://localhost/ (hub); chat at http://localhost:8080/ or http://localhost/chat' -f $StartServerScript)
} else {
    Write-Host ('  - Next: start Docker Desktop; when it is idle, run {0}' -f $StartServerScript)
}
