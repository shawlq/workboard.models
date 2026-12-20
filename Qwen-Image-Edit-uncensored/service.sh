#!/usr/bin/env bash
# Qwen-Image-Edit-uncensored (sd-server) 服务管理：./service.sh start|stop|restart|status
# start.sh 为前台 exec；本脚本负责 nohup 后台化
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=../comm/lib.sh
source "$(cd "$(dirname "$0")" && pwd)/../comm/lib.sh"

NAME="Qwen-Image-Edit-uncensored"
ROOT="${ROOT:-/home/atom}"
PID_FILE="${PID_FILE:-${ROOT}/logs/sd-server-qwen-image-edit.pid}"
LOG_FILE="${LOG_FILE:-${ROOT}/logs/sd-server-qwen-image-edit.log}"
HOST_PORT="${HOST_PORT:-7861}"
START_SCRIPT="${START_SCRIPT:-./start.sh}"
SULPHUR_SERVICE="${SULPHUR_SERVICE:-${MODELS_ROOT}/Sulphur3-uncensored/service.sh}"
QWEN_IMAGE_SERVICE="${QWEN_IMAGE_SERVICE:-${MODELS_ROOT}/Qwen-Image-uncensored/service.sh}"

health_ok() {
  curl -sf --max-time 2 "http://127.0.0.1:${HOST_PORT}/v1/models" >/dev/null 2>&1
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

  # 与现有 Qwen-Image / Sulphur 互斥（统一内存）
  stop_peer_service "${NAME}" "Sulphur3" "${SULPHUR_SERVICE}"
  stop_peer_service "${NAME}" "Qwen-Image" "${QWEN_IMAGE_SERVICE}"

  if ! ensure_executable "${START_SCRIPT}"; then
    echo "${NAME}: start script not found: ${START_SCRIPT}" >&2
    return 1
  fi

  mkdir -p "$(dirname "$LOG_FILE")" "$(dirname "$PID_FILE")"
  ensure_image_gateway || true

  echo "${NAME}: starting via ${START_SCRIPT}..."
  nohup bash "${START_SCRIPT}" >>"${LOG_FILE}" 2>&1 &
  echo $! >"$PID_FILE"

  local pid
  pid=$(pid_from_file "$PID_FILE")
  for _ in $(seq 1 30); do
    if ! is_pid_running "${pid:-}"; then
      echo "${NAME}: process exited early (see ${LOG_FILE})" >&2
      rm -f "$PID_FILE"
      return 1
    fi
    if health_ok || port_listening "$HOST_PORT"; then
      echo "${NAME}: started (pid ${pid}, port ${HOST_PORT})"
      echo "  log: ${LOG_FILE}"
      return 0
    fi
    sleep 0.5
  done

  echo "${NAME}: started process (pid ${pid}) but port ${HOST_PORT} not ready yet; check ${LOG_FILE}"
  return 0
}

cmd_stop() {
  local pid
  pid=$(pid_from_file "$PID_FILE")
  if is_pid_running "${pid:-}"; then
    kill "$pid" 2>/dev/null || true
    for _ in $(seq 1 20); do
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

  pkill -f "sd-server --listen-ip .* --listen-port ${HOST_PORT}" 2>/dev/null || true
  pkill -f "sd-server .*--listen-port ${HOST_PORT}" 2>/dev/null || true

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
