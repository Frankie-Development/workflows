#!/usr/bin/env bash
set -euo pipefail

RUNNER_DIR="/home/runner/actions-runner"
cd "$RUNNER_DIR"

RUNNER_URL="${RUNNER_URL:-https://github.com/Frankie-Devs}"
RUNNER_NAME="${RUNNER_NAME:-umbrelos-$(hostname)}"
RUNNER_LABELS="${RUNNER_LABELS:-local-builder}"
RUNNER_GROUP="${RUNNER_GROUP:-Default}"
RUNNER_WORKDIR="${RUNNER_WORKDIR:-_work}"
RUNNER_EPHEMERAL="${RUNNER_EPHEMERAL:-false}"

fetch_reg_token() {
  local url="$1"
  local pat="$2"
  local path="${url#https://github.com/}"
  path="${path%/}"
  local api_endpoint
  if [[ "$path" == */* ]]; then
    api_endpoint="https://api.github.com/repos/${path}/actions/runners/registration-token"
  else
    api_endpoint="https://api.github.com/orgs/${path}/actions/runners/registration-token"
  fi

  local resp
  resp="$(curl -fsSL -X POST \
    -H "Accept: application/vnd.github+json" \
    -H "Authorization: Bearer ${pat}" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    "$api_endpoint")"
  printf '%s' "$resp" | jq -r '.token // empty'
}

if [ ! -f ".runner" ]; then
  TOKEN="${RUNNER_TOKEN:-}"
  if [ -z "$TOKEN" ] && [ -n "${GITHUB_PAT:-}" ]; then
    echo "Obteniendo registration token desde GitHub API para ${RUNNER_URL}..."
    TOKEN="$(fetch_reg_token "$RUNNER_URL" "$GITHUB_PAT")"
  fi

  if [ -z "$TOKEN" ]; then
    echo "ERROR: Define GITHUB_PAT (recomendado) o RUNNER_TOKEN en el archivo .env para registrar el runner." >&2
    exit 1
  fi

  CONFIG_ARGS=(
    --url "$RUNNER_URL"
    --token "$TOKEN"
    --name "$RUNNER_NAME"
    --labels "$RUNNER_LABELS"
    --runnergroup "$RUNNER_GROUP"
    --work "$RUNNER_WORKDIR"
    --unattended
    --replace
  )

  if [ "$RUNNER_EPHEMERAL" = "true" ]; then
    CONFIG_ARGS+=(--ephemeral)
  fi

  echo "Registrando runner '${RUNNER_NAME}' en ${RUNNER_URL} con etiquetas [${RUNNER_LABELS}]..."
  ./config.sh "${CONFIG_ARGS[@]}"
fi

cleanup() {
  echo "Recibida señal de apagado; deteniendo GitHub Actions runner..."
  exit 0
}
trap cleanup SIGTERM SIGINT

exec ./run.sh
