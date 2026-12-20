#!/usr/bin/env bash
# Qwen3.6-35B-uncensored 服务管理：./service.sh start|stop|restart|status
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=../comm/lib.sh
source "$(cd "$(dirname "$0")" && pwd)/../comm/lib.sh"

NAME="Qwen3.6-35B-uncensored"
CONTAINER_NAME="${CONTAINER_NAME:-vllm-qwen36-35b-hauhau-uncensored}"
HOST_PORT="${HOST_PORT:-8000}"
START_SCRIPT="${START_SCRIPT:-./start.sh}"
SULPHUR_SERVICE="${SULPHUR_SERVICE:-${MODELS_ROOT}/Sulphur3-uncensored/service.sh}"
QWEN4_SERVICE="${QWEN4_SERVICE:-${MODELS_ROOT}/Qwen4-35B-A3B-FP8/service.sh}"

cmd_status() {
  if docker_container_running "${CONTAINER_NAME}"; then
    local state
    state=$(docker inspect -f '{{.State.Status}}' "${CONTAINER_NAME}" 2>/dev/null || echo unknown)
    echo "${NAME}: running (container ${CONTAINER_NAME}, port ${HOST_PORT}, state ${state})"
    return 0
  fi
  if docker_container_exists "${CONTAINER_NAME}"; then
    echo "${NAME}: stopped (container ${CONTAINER_NAME} exists, port ${HOST_PORT})"
    return 1
  fi
  echo "${NAME}: stopped (no container ${CONTAINER_NAME}, port ${HOST_PORT})"
  return 1
}

cmd_start() {
  if docker_container_running "${CONTAINER_NAME}"; then
    echo "${NAME}: already running (container ${CONTAINER_NAME})"
    return 0
  fi

  stop_peer_service "${NAME}" "Sulphur3" "${SULPHUR_SERVICE}"
  stop_peer_service "${NAME}" "Qwen4-35B" "${QWEN4_SERVICE}"

  if ! ensure_executable "${START_SCRIPT}"; then
    echo "${NAME}: start script not found: ${START_SCRIPT}" >&2
    return 1
  fi

  echo "${NAME}: starting via ${START_SCRIPT}..."
  CONTAINER_NAME="${CONTAINER_NAME}" bash "${START_SCRIPT}"
  if docker_container_running "${CONTAINER_NAME}"; then
    echo "${NAME}: started (container ${CONTAINER_NAME}, port ${HOST_PORT})"
    return 0
  fi
  echo "${NAME}: failed to start container ${CONTAINER_NAME}" >&2
  return 1
}

cmd_stop() {
  if ! docker_container_exists "${CONTAINER_NAME}"; then
    echo "${NAME}: already stopped (no container)"
    return 0
  fi
  if ! docker_container_running "${CONTAINER_NAME}"; then
    echo "${NAME}: already stopped"
    return 0
  fi
  docker stop "${CONTAINER_NAME}" >/dev/null
  echo "${NAME}: stopped (container ${CONTAINER_NAME})"
}

cmd_restart() {
  cmd_stop || true
  cmd_start
}

usage() {
  echo "Usage: $0 {start|stop|restart|status}"
  exit 1
}

case "${1:-}" in
  start)   cmd_start ;;
  stop)    cmd_stop ;;
  restart) cmd_restart ;;
  status)  cmd_status ;;
  *)       usage ;;
esac
