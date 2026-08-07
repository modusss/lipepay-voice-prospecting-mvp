#!/usr/bin/env bash

# Essential: starts only the Voice Gateway. The Rails control plane lives in the
# separate LPvoz repository (e.g. ~/Desktop/lpvoz → github.com/modusss/LPvoz).

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATEWAY_PORT="${GATEWAY_PORT:-3100}"
ENV_FILE="${ROOT_DIR}/.env"
NODE_PID=""

log() {
  printf '\n[Voice Gateway] %s\n' "$1"
}

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    printf '[Voice Gateway] Comando obrigatório não encontrado: %s\n' "$1" >&2
    exit 1
  fi
}

assert_port_available() {
  local service_name="$1"
  local service_port="$2"

  if lsof -nP -iTCP:"${service_port}" -sTCP:LISTEN >/dev/null 2>&1; then
    printf '[Voice Gateway] A porta %s de %s já está em uso.\n' "${service_port}" "${service_name}" >&2
    lsof -nP -iTCP:"${service_port}" -sTCP:LISTEN >&2
    exit 1
  fi
}

cleanup() {
  trap - EXIT INT TERM
  log "Encerrando serviço..."

  if [[ -n "${NODE_PID}" ]] && kill -0 "${NODE_PID}" 2>/dev/null; then
    kill "${NODE_PID}" 2>/dev/null || true
    wait "${NODE_PID}" 2>/dev/null || true
  fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

require_command node
require_command npm
require_command curl
require_command lsof

if [[ ! -f "${ENV_FILE}" ]]; then
  printf '[Voice Gateway] Arquivo .env ausente. Copie .env.example e configure as credenciais antes de iniciar.\n' >&2
  exit 1
fi

assert_port_available "Voice Gateway" "${GATEWAY_PORT}"

log "Verificando dependências Node..."
if [[ ! -d "${ROOT_DIR}/node_modules" ]]; then
  (cd "${ROOT_DIR}" && npm install)
fi

log "Iniciando Voice Gateway na porta ${GATEWAY_PORT}..."
(
  cd "${ROOT_DIR}"
  PORT="${GATEWAY_PORT}" \
    exec "${ROOT_DIR}/node_modules/.bin/tsx" src/server.ts
) &
NODE_PID=$!

attempt=0
while (( attempt < 60 )); do
  if curl --fail --silent --show-error --output /dev/null "http://127.0.0.1:${GATEWAY_PORT}/health" 2>/dev/null; then
    log "Gateway respondeu em http://127.0.0.1:${GATEWAY_PORT}/health"
    break
  fi

  if ! kill -0 "${NODE_PID}" 2>/dev/null; then
    printf '[Voice Gateway] Processo encerrou antes de ficar disponível.\n' >&2
    exit 1
  fi

  attempt=$((attempt + 1))
  sleep 1
done

if (( attempt >= 60 )); then
  printf '[Voice Gateway] Tempo esgotado aguardando healthcheck.\n' >&2
  exit 1
fi

log "Pronto. Dashboard: http://localhost:${GATEWAY_PORT}/dashboard"
printf '[Voice Gateway] Para o plano de controle Rails, use o repositório LPvoz separado.\n'
printf '[Voice Gateway] Pressione Ctrl+C para encerrar.\n\n'

while kill -0 "${NODE_PID}" 2>/dev/null; do
  sleep 2
done

printf '[Voice Gateway] Processo encerrado inesperadamente.\n' >&2
exit 1
