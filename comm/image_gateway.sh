#!/usr/bin/env bash
# 稳定图像入口：:7862 → 当前存活的 Image(:7860) 或 Image Edit(:7861)
# 用法: ./image_gateway.sh start|stop|restart|status
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
COMM="$(cd "$(dirname "$0")" && pwd)"
NAME="sd-image-gateway"
HOST_PORT="${HOST_PORT:-7862}"
PID_FILE="${PID_FILE:-${ROOT}/logs/sd-image-gateway.pid}"
LOG_FILE="${LOG_FILE:-${ROOT}/logs/sd-image-gateway.log}"
PY="${PY:-${COMM}/image_gateway.py}"

health_ok() {
  curl -sf --max-time 2 "http://127.0.0.1:${HOST_PORT}/health" >/dev/null 2>&1 \
    || curl -sf --max-time 2 "http://127.0.0.1:${HOST_PORT}/v1/models" >/dev/null 2>&1
}

pid_running() {
  local pid="${1:-}"
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

cmd_status() {
  local pid=""
  if [[ -f "$PID_FILE" ]]; then
    pid=$(tr -d '[:space:]' < "$PID_FILE")
  fi
  if pid_running "$pid"; then
    echo "${NAME}: running (pid ${pid}, port ${HOST_PORT})"
    return 0
  fi
  if health_ok; then
    echo "${NAME}: running (port ${HOST_PORT}, health ok)"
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
  if [[ ! -f "$PY" ]]; then
    echo "${NAME}: missing ${PY}" >&2
    return 1
  fi
  mkdir -p "$(dirname "$LOG_FILE")" "$(dirname "$PID_FILE")"
  echo "${NAME}: starting on :${HOST_PORT}..."
  nohup python3 "$PY" --host 0.0.0.0 --port "$HOST_PORT" >>"${LOG_FILE}" 2>&1 &
  echo $! >"$PID_FILE"
  local pid
  pid=$(tr -d '[:space:]' < "$PID_FILE")
  for _ in $(seq 1 30); do
    if ! pid_running "$pid"; then
      echo "${NAME}: process exited early (see ${LOG_FILE})" >&2
      rm -f "$PID_FILE"
      return 1
    fi
    if curl -sf --max-time 1 "http://127.0.0.1:${HOST_PORT}/health" >/dev/null 2>&1; then
      echo "${NAME}: started (pid ${pid}, port ${HOST_PORT})"
      return 0
    fi
    sleep 0.2
  done
  echo "${NAME}: started process (pid ${pid}) but :${HOST_PORT} not ready; check ${LOG_FILE}" >&2
  return 1
}

cmd_stop() {
  local pid=""
  if [[ -f "$PID_FILE" ]]; then
    pid=$(tr -d '[:space:]' < "$PID_FILE")
  fi
  if pid_running "$pid"; then
    kill "$pid" 2>/dev/null || true
    for _ in $(seq 1 20); do
      pid_running "$pid" || break
      sleep 0.1
    done
    pid_running "$pid" && kill -9 "$pid" 2>/dev/null || true
  fi
  rm -f "$PID_FILE"
  pkill -f "${COMM}/image_gateway.py" 2>/dev/null || true
  echo "${NAME}: stopped"
  return 0
}

cmd_restart() {
  cmd_stop || true
  cmd_start
}

case "${1:-}" in
  start) cmd_start ;;
  stop) cmd_stop ;;
  restart) cmd_restart ;;
  status) cmd_status ;;
  *)
    echo "Usage: $0 {start|stop|restart|status}"
    exit 1
    ;;
esac
