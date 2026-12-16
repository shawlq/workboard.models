#!/usr/bin/env bash
# 启动 ComfyUI（Sulphur-3 / MiniMax-H3）于 :8188
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
COMFY_ROOT="${COMFY_ROOT:-${ROOT}/comfyui-h3/ComfyUI}"
LOG="${LOG:-${ROOT}/logs/comfyui-sulphur3.log}"
PID_FILE="${PID_FILE:-${ROOT}/logs/comfyui-sulphur3.pid}"
PORT="${PORT:-8188}"
FAST="${FAST:-autotune}"

if [[ ! -x "${COMFY_ROOT}/.venv/bin/python" ]]; then
  echo "错误: 未找到 ${COMFY_ROOT}/.venv ，请先运行 setup_comfyui_sulphur3.sh" >&2
  exit 1
fi
if [[ ! -f "${COMFY_ROOT}/main.py" ]]; then
  echo "错误: 未找到 ${COMFY_ROOT}/main.py" >&2
  exit 1
fi

mkdir -p "$(dirname "$LOG")"

if curl -sf --max-time 2 "http://127.0.0.1:${PORT}/system_stats" >/dev/null 2>&1; then
  echo "ComfyUI 已在 :${PORT} 运行"
  exit 0
fi

if [[ -f "$PID_FILE" ]]; then
  old="$(cat "$PID_FILE" 2>/dev/null || true)"
  if [[ -n "$old" ]] && kill -0 "$old" 2>/dev/null; then
    echo "已有 PID $old，等待端口..."
    exit 0
  fi
  rm -f "$PID_FILE"
fi

echo "启动 ComfyUI → :${PORT} （日志 ${LOG}）"
cd "$COMFY_ROOT"
nohup .venv/bin/python main.py \
  --listen 0.0.0.0 \
  --port "$PORT" \
  --fast $FAST \
  >>"$LOG" 2>&1 &
echo $! >"$PID_FILE"
echo "pid=$(cat "$PID_FILE")"
