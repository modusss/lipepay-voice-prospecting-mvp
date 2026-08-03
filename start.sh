#!/usr/bin/env bash

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAILS_DIR="${ROOT_DIR}/apps/lpvoz"
RAILS_PORT="${RAILS_PORT:-3002}"
GATEWAY_PORT="${GATEWAY_PORT:-3100}"
RAILS_PID_FILE="${RAILS_DIR}/tmp/pids/server-${RAILS_PORT}.pid"
ENV_FILE="${ROOT_DIR}/.env"
NODE_PID=""
RAILS_PID=""

log() {
  printf '\n[LPVoz] %s\n' "$1"
}

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    printf '[LPVoz] Comando obrigatório não encontrado: %s\n' "$1" >&2
    exit 1
  fi
}

assert_port_available() {
  local service_name="$1"
  local service_port="$2"

  if lsof -nP -iTCP:"${service_port}" -sTCP:LISTEN >/dev/null 2>&1; then
    printf '[LPVoz] A porta %s de %s já está em uso.\n' "${service_port}" "${service_name}" >&2
    lsof -nP -iTCP:"${service_port}" -sTCP:LISTEN >&2
    exit 1
  fi
}

read_gateway_secret() {
  local env_key=""
  local env_value=""
  GATEWAY_SHARED_SECRET=""

  while IFS='=' read -r env_key env_value; do
    if [[ "${env_key}" == "VOICE_GATEWAY_SHARED_SECRET" ]]; then
      GATEWAY_SHARED_SECRET="${env_value%$'\r'}"
      break
    fi
  done < "${ENV_FILE}"

  if [[ ${#GATEWAY_SHARED_SECRET} -lt 32 ]]; then
    printf '[LPVoz] VOICE_GATEWAY_SHARED_SECRET precisa ter ao menos 32 caracteres em .env.\n' >&2
    exit 1
  fi
}

wait_for_service() {
  local service_name="$1"
  local health_url="$2"
  local process_id="$3"
  local attempt=0

  while (( attempt < 60 )); do
    if curl --fail --silent --show-error --output /dev/null "${health_url}" 2>/dev/null; then
      printf '[LPVoz] %s respondeu em %s\n' "${service_name}" "${health_url}"
      return 0
    fi

    if ! kill -0 "${process_id}" 2>/dev/null; then
      printf '[LPVoz] %s encerrou antes de ficar disponível.\n' "${service_name}" >&2
      return 1
    fi

    attempt=$((attempt + 1))
    sleep 1
  done

  printf '[LPVoz] Tempo esgotado aguardando %s em %s\n' "${service_name}" "${health_url}" >&2
  return 1
}

cleanup() {
  local process_id=""

  trap - EXIT INT TERM
  log "Encerrando serviços..."

  for process_id in "${RAILS_PID}" "${NODE_PID}"; do
    if [[ -n "${process_id}" ]] && kill -0 "${process_id}" 2>/dev/null; then
      kill "${process_id}" 2>/dev/null || true
    fi
  done

  for process_id in "${RAILS_PID}" "${NODE_PID}"; do
    if [[ -n "${process_id}" ]]; then
      wait "${process_id}" 2>/dev/null || true
    fi
  done
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

require_command ruby
require_command bundle
require_command node
require_command npm
require_command curl
require_command lsof

if [[ ! -f "${ENV_FILE}" ]]; then
  printf '[LPVoz] Arquivo .env ausente. Copie .env.example e configure as credenciais antes de iniciar.\n' >&2
  exit 1
fi

read_gateway_secret
assert_port_available "Rails" "${RAILS_PORT}"
assert_port_available "Voice Gateway" "${GATEWAY_PORT}"

log "Verificando dependências Node..."
if [[ ! -d "${ROOT_DIR}/node_modules" ]]; then
  (cd "${ROOT_DIR}" && npm install)
fi

log "Verificando dependências Rails..."
if ! (cd "${RAILS_DIR}" && bundle check >/dev/null 2>&1); then
  (cd "${RAILS_DIR}" && bundle install)
fi

log "Aplicando migrações..."
(cd "${RAILS_DIR}" && bin/rails db:migrate)

log "Pré-compilando assets..."
(cd "${RAILS_DIR}" && bin/rails assets:precompile)

log "Iniciando Voice Gateway na porta ${GATEWAY_PORT}..."
(
  cd "${ROOT_DIR}"
  PORT="${GATEWAY_PORT}" \
    CONTROL_PLANE_CALLBACK_URL="http://127.0.0.1:${RAILS_PORT}/internal/v1/voice_events" \
    exec "${ROOT_DIR}/node_modules/.bin/tsx" src/server.ts
) &
NODE_PID=$!

log "Iniciando Rails na porta ${RAILS_PORT}..."
(
  cd "${RAILS_DIR}"
  PORT="${RAILS_PORT}" \
    VOICE_GATEWAY_ADAPTER="http" \
    VOICE_GATEWAY_URL="http://127.0.0.1:${GATEWAY_PORT}" \
    VOICE_GATEWAY_SHARED_SECRET="${GATEWAY_SHARED_SECRET}" \
    exec bin/rails server -p "${RAILS_PORT}" -P "${RAILS_PID_FILE}"
) &
RAILS_PID=$!

wait_for_service "Voice Gateway" "http://127.0.0.1:${GATEWAY_PORT}/health" "${NODE_PID}"
wait_for_service "Rails" "http://127.0.0.1:${RAILS_PORT}/up" "${RAILS_PID}"

log "Ambiente pronto. Abra http://localhost:${RAILS_PORT}"
printf '[LPVoz] Pressione Ctrl+C para encerrar Rails e Voice Gateway.\n\n'

while kill -0 "${NODE_PID}" 2>/dev/null && kill -0 "${RAILS_PID}" 2>/dev/null; do
  sleep 2
done

printf '[LPVoz] Um dos serviços foi encerrado inesperadamente.\n' >&2
exit 1
