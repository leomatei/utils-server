#!/usr/bin/env bash
#
# Installs Docker Desktop, Ollama, and pulls a small LLM for the local
# Open WebUI + Ollama stack (macOS, Apple Silicon or Intel).
#
# Uses Homebrew. Docker Desktop needs to run once before its CLI works, so the
# script launches it and waits for the engine to answer.
#
# Usage:
#   ./macos/setup-macos.sh
#   ./macos/setup-macos.sh --model qwen3:4b
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=macos/common.sh
source "$SCRIPT_DIR/common.sh"

# Open WebUI sends a "tools" array with chat requests, and Ollama rejects that
# outright for models without the tools capability (tinyllama, most 1B models),
# so the default here has to be tool-capable.
MODEL="llama3.2:3b"

usage() {
    cat <<EOF
Usage: ${BASH_SOURCE[0]} [--model NAME]

  --model NAME   Ollama model to pull (default: $MODEL).
                 Browse names at https://ollama.com/library
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
    -m | --model)
        [ $# -ge 2 ] || {
            err "--model needs a value."
            exit 1
        }
        MODEL="$2"
        shift 2
        ;;
    -h | --help)
        usage
        exit 0
        ;;
    *)
        err "Unknown argument: $1"
        usage
        exit 1
        ;;
    esac
done

[ "$(uname -s)" = "Darwin" ] || {
    err "This script is for macOS. On Windows use windows\\setup-windows.ps1."
    exit 1
}

if [ "$(uname -m)" != "arm64" ]; then
    warn "Not an Apple Silicon Mac; Ollama will run on the CPU and be noticeably slower."
fi

if ! ensure_brew_on_path; then
    err "Homebrew was not found. Install it, then run this script again:

  /bin/bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\"
"
    exit 1
fi

# --- Docker Desktop ---
if ensure_docker_cli_on_path; then
    info "Docker CLI already available - skipping Docker Desktop install."
elif [ -d /Applications/Docker.app ]; then
    info "Docker Desktop is installed but has not been launched yet."
else
    info "Installing Docker Desktop (brew cask: docker-desktop); Homebrew may ask for your password..."
    brew install --cask docker-desktop
fi

# --- Ollama ---
if have_cmd ollama || [ -d /Applications/Ollama.app ]; then
    info "Ollama already installed - skipping."
else
    info "Installing Ollama (brew cask: ollama-app)..."
    brew install --cask ollama-app
fi

if ! have_cmd ollama && [ -x /Applications/Ollama.app/Contents/Resources/ollama ]; then
    PATH="$PATH:/Applications/Ollama.app/Contents/Resources"
    export PATH
fi

if ! have_cmd ollama; then
    err "The 'ollama' command was not found after install. Open a new terminal and run:

  ollama pull $MODEL
"
    exit 1
fi

if ! ensure_ollama_running; then
    err "Ollama did not start. Open the Ollama app manually, then re-run this script."
    exit 1
fi

# Kick Docker Desktop off first so its VM boots while the weights download.
engine_ready=0
if docker_engine_ready; then
    engine_ready=1
else
    info "Starting Docker Desktop in the background..."
    start_docker_desktop || warn "Could not launch Docker Desktop; open it from Applications."
fi

info "Pulling model '$MODEL' (first run downloads weights; may take a while)..."
ollama pull "$MODEL"

if ! ollama show "$MODEL" 2>/dev/null | awk '/Capabilities/,/^$/' | grep -qw tools; then
    warn "'$MODEL' has no 'tools' capability. Open WebUI sends tools with every chat
request, so Ollama will answer with \"$MODEL does not support tools\". Either pick a
tool-capable model (llama3.2:3b, qwen3:4b, mistral-nemo) or turn off tools in
Open WebUI: Settings > Chat > Advanced > Function Calling."
fi

if [ "$engine_ready" -ne 1 ] && wait_docker_engine; then
    engine_ready=1
fi

if [ "$engine_ready" -ne 1 ]; then
    warn "The Docker engine did not become ready in time. Open Docker Desktop, finish
any first-run wizard, then run ./macos/start-server.sh from this repo."
fi

info ""
info "Setup finished."
info "  - Model: $MODEL"
if [ "$engine_ready" -eq 1 ]; then
    info "  - Next: run ./macos/start-server.sh - then http://localhost/ (hub); chat at http://localhost:8080/ or http://localhost/chat"
else
    info "  - Next: start Docker Desktop; once it is idle, run ./macos/start-server.sh"
fi
