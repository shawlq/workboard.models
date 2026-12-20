#!/usr/bin/env bash
# 切换到 video：停 Qwen3.6 + Qwen-Image，起 Sulphur3
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
MODELS="${MODELS:-${ROOT}/workdir/workboard/models}"
COMM="${COMM:-${MODELS}/comm}"

echo "==> [mode_video] 停 Qwen3.6 + Qwen-Image + Qwen-Image-Edit"
"${MODELS}/Qwen3.6-35B-uncensored/service.sh" stop || true
"${MODELS}/Qwen-Image-uncensored/service.sh" stop || true
"${MODELS}/Qwen-Image-Edit-uncensored/service.sh" stop || true
sleep 2

echo "==> [mode_video] 起 Sulphur3"
"${MODELS}/Sulphur3-uncensored/service.sh" start

echo "==> 等待 ComfyUI..."
for i in $(seq 1 120); do
  if curl -sf --max-time 2 'http://127.0.0.1:8188/system_stats' >/dev/null 2>&1; then
    echo "OK: ComfyUI 就绪"
    echo "==> [mode_video] 配置 Open WebUI → Sulphur-3 / ComfyUI 视频连接"
    bash "${COMM}/configure_webui_mode.sh" video
    bash "${COMM}/mode_status.sh"
    echo
    echo "WebUI: http://127.0.0.1:12003  → 选聊天模型，开「Video」"
    echo "ComfyUI: http://127.0.0.1:8188"
    exit 0
  fi
  sleep 3
done

echo "超时：请检查 ${ROOT}/logs/comfyui-sulphur3.log" >&2
bash "${COMM}/mode_status.sh" || true
exit 1
