#!/usr/bin/env bash
# Shared helpers for workboard model service scripts.
# Usage from a model dir:
#   source "$(cd "$(dirname "$0")" && pwd)/../comm/lib.sh"

MODELS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMM_ROOT="${MODELS_ROOT}/comm"

is_pid_running() {
  local pid=$1
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

pid_from_file() {
  local file=$1
  if [[ -f "$file" ]]; then
    tr -d '[:space:]' < "$file"
  fi
}

pid_from_port() {
  local port=$1
  ss -tlnp 2>/dev/null | awk -v p=":${port}" '
    $4 ~ p"$" {
      if (match($0, /pid=([0-9]+)/, m)) { print m[1]; exit }
    }'
}

port_listening() {
  local port=$1
  ss -tln 2>/dev/null | grep -qE "[:.]${port}\\b"
}

docker_container_exists() {
  local name=$1
  docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx "${name}"
}

docker_container_running() {
  local name=$1
  docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "${name}"
}

# Stop a peer model via its service.sh if currently running.
# Args: caller_name label absolute_service_path
stop_peer_service() {
  local caller=$1
  local label=$2
  local peer=$3
  if [[ -n "${peer}" && -x "${peer}" ]]; then
    if "${peer}" status >/dev/null 2>&1; then
      echo "${caller}: stopping conflicting ${label} (VRAM)..."
      "${peer}" stop || true
    fi
  fi
}

ensure_executable() {
  local path=$1
  if [[ -f "${path}" && ! -x "${path}" ]]; then
    chmod +x "${path}"
  fi
  [[ -f "${path}" ]]
}

# WebUI / 聊天模型始终访问 :7862；由网关转到当前 Image 或 Image Edit。
ensure_image_gateway() {
  local gw="${COMM_ROOT}/image_gateway.sh"
  if [[ -f "${gw}" ]]; then
    chmod +x "${gw}" 2>/dev/null || true
    bash "${gw}" start
  fi
}
