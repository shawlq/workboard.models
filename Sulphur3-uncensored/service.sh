#!/usr/bin/env bash
# Sulphur3-uncensored (ComfyUI) 服务管理：./service.sh start|stop|restart|status
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=../comm/lib.sh
source "$(cd "$(dirname "$0")" && pwd)/../comm/lib.sh"

NAME="Sulphur3-uncensored"
ROOT="${ROOT:-/home/atom}"
PID_FILE="${PID_FILE:-${ROOT}/logs/comfyui-sulphur3.pid}"
HOST_PORT="${HOST_PORT:-8188}"
START_SCRIPT="${START_SCRIPT:-./start.sh}"
QWEN36_SERVICE="${QWEN36_SERVICE:-${MODELS_ROOT}/Qwen3.6-35B-uncensored/service.sh}"
QWEN4_SERVICE="${QWEN4_SERVICE:-${MODELS_ROOT}/Qwen4-35B-A3B-FP8/service.sh}"
QWEN_IMAGE_SERVICE="${QWEN_IMAGE_SERVICE:-${MODELS_ROOT}/Qwen-Image-uncensored/service.sh}"
QWEN_IMAGE_EDIT_SERVICE="${QWEN_IMAGE_EDIT_SERVICE:-${MODELS_ROOT}/Qwen-Image-Edit-uncensored/service.sh}"

health_ok() {
  curl -sf --max-time 2 "http://127.0.0.1:${HOST_PORT}/system_stats" >/dev/null 2>&1
}

cmd_status() {
  local pid
  pid=$(pid_from_file "$PID_FILE")
  if is_pid_running "${pid:-}"; then
    echo "${NAME}: running (pid ${pid}, port ${HOST_PORT})"
    return 0
  fi
  if health_ok; then
    pid=$(pid_from_port "$HOST_PORT")
    if is_pid_running "${pid:-}"; then
      echo "${NAME}: running (pid ${pid}, port ${HOST_PORT}, no pidfile)"
      return 0
    fi
    echo "${NAME}: running (port ${HOST_PORT}, health ok)"
    return 0
  fi
  pid=$(pid_from_port "$HOST_PORT")
  if is_pid_running "${pid:-}"; then
    echo "${NAME}: running (pid ${pid}, port ${HOST_PORT}, no pidfile)"
    return 0
  fi
  echo "${NAME}: stopped (port ${HOST_PORT})"
  return 1
}

cmd_start() {
  if cmd_status >/dev/null 2>&1; then
    echo "${NAME}: already running"
    return 0
  fi

  stop_peer_service "${NAME}" "Qwen3.6-35B" "${QWEN36_SERVICE}"
  stop_peer_service "${NAME}" "Qwen4-35B" "${QWEN4_SERVICE}"
  stop_peer_service "${NAME}" "Qwen-Image" "${QWEN_IMAGE_SERVICE}"
  stop_peer_service "${NAME}" "Qwen-Image-Edit" "${QWEN_IMAGE_EDIT_SERVICE}"

  if ! ensure_executable "${START_SCRIPT}"; then
    echo "${NAME}: start script not found: ${START_SCRIPT}" >&2
    return 1
  fi

  echo "${NAME}: starting via ${START_SCRIPT}..."
  bash "${START_SCRIPT}"
  sleep 0.5
  if cmd_status >/dev/null 2>&1; then
    echo "${NAME}: started (port ${HOST_PORT})"
    return 0
  fi
  echo "${NAME}: start invoked; waiting for port ${HOST_PORT} (check log)"
  return 0
}

cmd_stop() {
  local pid
  pid=$(pid_from_file "$PID_FILE")
  if is_pid_running "${pid:-}"; then
    kill "$pid" 2>/dev/null || true
    for _ in $(seq 1 15); do
      if ! is_pid_running "$pid"; then
        break
      fi
      sleep 0.2
    done
    if is_pid_running "$pid"; then
      kill -9 "$pid" 2>/dev/null || true
    fi
  fi
  rm -f "$PID_FILE"

  pkill -f 'ComfyUI/main.py' 2>/dev/null || true
  pkill -f 'python.*main.py.*--port 8188' 2>/dev/null || true

  pid=$(pid_from_port "$HOST_PORT")
  if is_pid_running "${pid:-}"; then
    kill "$pid" 2>/dev/null || true
    sleep 0.5
    kill -9 "$pid" 2>/dev/null || true
  fi

  echo "${NAME}: stopped"
  return 0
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
