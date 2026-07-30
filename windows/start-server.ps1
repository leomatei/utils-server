<#
.SYNOPSIS
    Starts Ollama and brings up Open WebUI + NGINX via Docker Compose (Windows).

.EXAMPLE
    .\windows\start-server.ps1
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Get-LanIpv4Addresses {
    [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
        Where-Object {
            $_.OperationalStatus -eq 'Up' -and
            $_.NetworkInterfaceType -notin @(
                [System.Net.NetworkInformation.NetworkInterfaceType]::Loopback,
                [System.Net.NetworkInformation.NetworkInterfaceType]::Tunnel
            )
        } |
        ForEach-Object {
            $_.GetIPProperties().UnicastAddresses |
                Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' } |
                ForEach-Object { $_.Address.ToString() }
        } |
        Where-Object { $_ -ne '127.0.0.1' -and $_ -notlike '169.254.*' } |
        Sort-Object -Unique
}

$RepoRoot = Split-Path -Parent $PSScriptRoot

Write-Output "Starting Ollama"
Start-Job -ScriptBlock { ollama start } | Out-Null

Write-Output "Checking for Docker Compose..."
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Error "Docker is not installed or not on PATH. Install Docker Desktop."
    exit 1
}

Push-Location $RepoRoot
try {
    $null = docker compose version 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Docker Compose plugin is not available. Install/update Docker Desktop."
        exit 1
    }

    # Docker sends failures on stderr; 2>&1 avoids PowerShell printing NativeCommandError noise.
    $null = docker info 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Docker engine is not running. Start Docker Desktop for Windows and wait until it reports ""Docker is running"", then retry."
        exit 1
    }

    Write-Output "Pulling and starting containers..."
    docker compose up -d
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}

Write-Output ""
Write-Output "Server started on this PC:"
Write-Output "  Home (pick app):     http://localhost/"
Write-Output "  AI chat (WebUI):     http://localhost:8080/   (/chat redirects here)"
Write-Output "  Media (placeholder): http://localhost/media/"
$addrs = @(Get-LanIpv4Addresses)
if ($addrs.Count -eq 0) {
    Write-Output ""
    Write-Output "No LAN IPv4 addresses found for phone access (check Wi-Fi/Ethernet)."
} else {
    Write-Output ""
    Write-Output "On your phone (same Wi-Fi as this PC):"
    foreach ($ip in $addrs) {
        Write-Output "  http://$ip/              (home - pick app)"
        Write-Output "  http://$ip/chat           (redirect to AI chat :8080)"
        Write-Output "  http://$($ip):8080/       (AI chat direct)"
        Write-Output "  http://$ip/media/        (media - placeholder)"
    }
    Write-Output ""
    Write-Output "If nothing loads on the phone, allow inbound TCP 80 and 8080 in Windows Firewall."
}
