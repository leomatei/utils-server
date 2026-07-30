#!/usr/bin/env bash
# Shared helpers for the macOS setup/start scripts. Sourced, not executed.

OLLAMA_HEALTH_URL="http://127.0.0.1:11434/api/version"

info() { printf '%s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
err() { printf 'ERROR: %s\n' "$*" >&2; }

have_cmd() { command -v "$1" >/dev/null 2>&1; }

# Docker Desktop installs its CLI symlinks on first launch, so a freshly
# installed-but-never-opened app has the binaries only inside the bundle.
ensure_docker_cli_on_path() {
    have_cmd docker && return 0
    local dir
    for dir in /usr/local/bin /opt/homebrew/bin "/Applications/Docker.app/Contents/Resources/bin"; do
        if [ -x "$dir/docker" ]; then
            PATH="$PATH:$dir"
            export PATH
            return 0
        fi
    done
    return 1
}

ensure_brew_on_path() {
    have_cmd brew && return 0
    local brew_bin
    for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        if [ -x "$brew_bin" ]; then
            eval "$("$brew_bin" shellenv)"
            return 0
        fi
    done
    return 1
}

docker_engine_ready() {
    ensure_docker_cli_on_path || return 1
    docker info >/dev/null 2>&1
}

start_docker_desktop() {
    [ -d /Applications/Docker.app ] || return 1
    open -g -a Docker >/dev/null 2>&1
}

# Waits for `docker info` to succeed. Docker Desktop's first launch (VM boot,
# license screen) is slow, hence the generous default budget.
wait_docker_engine() {
    local attempts="${1:-60}" interval="${2:-5}" i
    for ((i = 1; i <= attempts; i++)); do
        if docker_engine_ready; then
            info "Docker engine is ready."
            return 0
        fi
        info "Waiting for Docker engine (${i}/${attempts})..."
        sleep "$interval"
    done
    return 1
}

ollama_api_ready() {
    curl -fsS --max-time 3 "$OLLAMA_HEALTH_URL" >/dev/null 2>&1
}

wait_ollama_api() {
    local attempts="${1:-30}" interval="${2:-2}" i
    for ((i = 1; i <= attempts; i++)); do
        if ollama_api_ready; then
            info "Ollama is serving on 127.0.0.1:11434."
            return 0
        fi
        info "Waiting for Ollama API (${i}/${attempts})..."
        sleep "$interval"
    done
    return 1
}

# The Ollama app runs its own server; only fall back to `ollama serve` when the
# app is absent, otherwise the two fight over port 11434.
ensure_ollama_running() {
    ollama_api_ready && return 0

    if [ -d /Applications/Ollama.app ]; then
        info "Starting Ollama..."
        open -g -a Ollama >/dev/null 2>&1 || true
    elif have_cmd ollama; then
        info "Starting 'ollama serve' in the background (log: /tmp/ollama-serve.log)..."
        nohup ollama serve >/tmp/ollama-serve.log 2>&1 &
    else
        return 1
    fi

    wait_ollama_api
}

# IPv4 addresses a phone on the same Wi-Fi could reach, excluding loopback,
# link-local and the virtual interfaces macOS creates for AirDrop/VPN/VMs.
lan_ipv4_addresses() {
    local iface details
    for iface in $(ifconfig -l 2>/dev/null); do
        case "$iface" in
        lo* | gif* | stf* | utun* | awdl* | llw* | anpi* | ipsec* | bridge* | vmenet* | ap1) continue ;;
        esac
        details="$(ifconfig "$iface" 2>/dev/null)" || continue
        if grep -q 'status:' <<<"$details" && ! grep -q 'status: active' <<<"$details"; then
            continue
        fi
        awk '$1 == "inet" { print $2 }' <<<"$details"
    done | grep -Ev '^(127\.|169\.254\.)' | sort -u || true
}
