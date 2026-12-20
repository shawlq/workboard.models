#!/usr/bin/env bash
# 切换到 chat_image：停 Sulphur，起 Qwen3.6 + Qwen-Image
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
MODELS="${MODELS:-${ROOT}/workdir/workboard/models}"
COMM="${COMM:-${MODELS}/comm}"

echo "==> [mode_chat_image] 停 Sulphur3 + Qwen-Image-Edit"
"${MODELS}/Sulphur3-uncensored/service.sh" stop || true
"${MODELS}/Qwen-Image-Edit-uncensored/service.sh" stop || true
sleep 1

echo "==> [mode_chat_image] 起 Qwen3.6-35B"
"${MODELS}/Qwen3.6-35B-uncensored/service.sh" start

echo "==> [mode_chat_image] 起 Qwen-Image"
"${MODELS}/Qwen-Image-uncensored/service.sh" start

echo "==> 等待健康检查..."
for i in $(seq 1 90); do
  v=0; s=0
  curl -sf --max-time 2 'http://127.0.0.1:8000/v1/models' >/dev/null 2>&1 && v=1 || true
  curl -sf --max-time 2 'http://127.0.0.1:7860/v1/models' >/dev/null 2>&1 && s=1 || true
  if [[ "$v" -eq 1 && "$s" -eq 1 ]]; then
    echo "OK: vLLM + sd-server 就绪"
    echo "==> [mode_chat_image] 配置 Open WebUI → Qwen-Image / sd-server 图像连接"
    bash "${COMM}/configure_webui_mode.sh" chat_image
    bash "${COMM}/mode_status.sh"
    echo
    echo "WebUI: http://127.0.0.1:12003  → 选 Qwen3.6 / Qwen4 / Qwen3.5-9B，开「图像生成」"
    echo "图像网关: http://127.0.0.1:7862  → 当前 Image 或 Image Edit"
    exit 0
  fi
  sleep 5
done

echo "超时：请检查 docker logs / ${ROOT}/logs/sd-server.log" >&2
bash "${COMM}/mode_status.sh" || true
exit 1
