#!/usr/bin/env bash
# Rebuild and restart Wyse services for new-project-server.
# Intended to run on the Wyse (GitHub Actions self-hosted runner or manual SSH).
set -euo pipefail

log() { printf '[deploy] %s\n' "$*"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Prefer Actions checkout; otherwise a fixed clone on the Wyse.
if [[ -n "${GITHUB_WORKSPACE:-}" ]]; then
  REPO_ROOT="${GITHUB_WORKSPACE}"
  PROJECT_DIR="${REPO_ROOT}/new-project-server"
else
  REPO_ROOT="$(cd "${PROJECT_DIR}/.." && pwd)"
fi

BRANCH="${DEPLOY_BRANCH:-production}"

log "repo=${REPO_ROOT}"
log "project=${PROJECT_DIR}"
log "branch=${BRANCH}"

if [[ ! -d "${PROJECT_DIR}" ]]; then
  log "ERROR: missing ${PROJECT_DIR}"
  exit 1
fi

cd "${REPO_ROOT}"

if [[ -z "${GITHUB_WORKSPACE:-}" ]]; then
  log "syncing git to origin/${BRANCH}"
  git fetch origin "${BRANCH}"
  git checkout "${BRANCH}"
  git pull --ff-only origin "${BRANCH}"
else
  log "using Actions workspace checkout (skip git pull)"
fi

cd "${PROJECT_DIR}"

if [[ ! -f .env ]]; then
  if [[ -f .env.example ]]; then
    log "creating .env from .env.example (edit secrets/paths on the host)"
    cp .env.example .env
  else
    log "WARNING: no .env or .env.example"
  fi
fi

if ! command -v docker >/dev/null 2>&1; then
  log "ERROR: docker not found on PATH"
  exit 1
fi

if docker compose version >/dev/null 2>&1; then
  COMPOSE=(docker compose)
elif command -v docker-compose >/dev/null 2>&1; then
  COMPOSE=(docker-compose)
else
  log "ERROR: docker compose not available"
  exit 1
fi

log "pulling images"
"${COMPOSE[@]}" pull || log "WARNING: pull failed for some images (continuing with build)"

log "rebuilding and restarting"
"${COMPOSE[@]}" up -d --build --remove-orphans

log "status"
"${COMPOSE[@]}" ps

if command -v curl >/dev/null 2>&1; then
  if curl -fsS --max-time 5 http://127.0.0.1:8088/healthz >/dev/null 2>&1; then
    log "gateway healthz OK"
  else
    log "WARNING: gateway healthz not ready yet (caddy may still be starting)"
  fi
fi

log "done — OnePlus gym API is not restarted by this script (phone-side)"
