#!/usr/bin/env bash
#
# Starts Ollama and brings up Open WebUI + NGINX via Docker Compose (macOS).
#
# Usage:
#   ./macos/start-server.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=macos/common.sh
source "$SCRIPT_DIR/common.sh"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

info "Starting Ollama"
if ! ensure_ollama_running; then
    err "Ollama is not installed or did not start. Run ./macos/setup-macos.sh first."
    exit 1
fi

info "Checking for Docker Compose..."
if ! ensure_docker_cli_on_path; then
    err "Docker is not installed or not on PATH. Install Docker Desktop (see ./macos/setup-macos.sh)."
    exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
    err "The Docker Compose plugin is not available. Install or update Docker Desktop."
    exit 1
fi

if ! docker_engine_ready; then
    info "Docker engine is not running; starting Docker Desktop..."
    if ! start_docker_desktop || ! wait_docker_engine; then
        err "Docker engine is not running. Start Docker Desktop and wait until it reports \"Docker Desktop is running\", then retry."
        exit 1
    fi
fi

info "Pulling and starting containers..."
(cd "$REPO_ROOT" && docker compose up -d)

info ""
info "Server started on this Mac:"
info "  Home (pick app):     http://localhost/"
info "  AI chat (WebUI):     http://localhost:8080/   (/chat redirects here)"
info "  Media (placeholder): http://localhost/media/"

# Newline-separated rather than an array: macOS ships bash 3.2, where expanding
# an empty array under `set -u` aborts the script.
addrs="$(lan_ipv4_addresses)"

info ""
if [ -z "$addrs" ]; then
    info "No LAN IPv4 addresses found for phone access (check Wi-Fi/Ethernet)."
else
    info "On your phone (same Wi-Fi as this Mac):"
    while IFS= read -r ip; do
        [ -n "$ip" ] || continue
        info "  http://$ip/               (home - pick app)"
        info "  http://$ip/chat           (redirect to AI chat :8080)"
        info "  http://$ip:8080/          (AI chat direct)"
        info "  http://$ip/media/         (media - placeholder)"
    done <<<"$addrs"
    info ""
    info "If nothing loads on the phone, allow Docker under System Settings >"
    info "Privacy & Security > Local Network, and check any third-party firewall."
fi
