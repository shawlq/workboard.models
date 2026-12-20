#!/usr/bin/env bash
# Qwen-Image-Edit-2511 Uncensored GGUF via stable-diffusion.cpp sd-server
# Open WebUI 固定走图像网关 http://host.docker.internal:7862/v1（本服务仍监听 :7861）
# 默认 QUANT=Q4_K_M（约 11.7G）；可 QUANT=Q6_K 或 QUANT=Q8_0
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
SD_BIN="${SD_BIN:-${ROOT}/sd-cpp/build/bin/sd-server}"
MODEL_DIR="${MODEL_DIR:-${ROOT}/models/qwen-image-edit-uncensored}"
HOST="${HOST:-0.0.0.0}"
PORT="${PORT:-7861}"
QUANT="${QUANT:-Q4_K_M}"

DIT="${DIT:-${MODEL_DIR}/split/diffusion_models/qwen-image-edit-2511-uncensored-${QUANT}.gguf}"
LLM="${LLM:-${MODEL_DIR}/split/text_encoders/Qwen2.5-VL-7B-Instruct-q4_0.gguf}"
# Qwen2.5-VL vision projector; required for /v1/images/edits
LLM_VISION="${LLM_VISION:-${MODEL_DIR}/split/text_encoders/Qwen2.5-VL-7B-Instruct-mmproj-f16.gguf}"
VAE="${VAE:-${MODEL_DIR}/split/vae/qwen_image_vae.safetensors}"

for f in "$SD_BIN" "$DIT" "$LLM" "$LLM_VISION" "$VAE"; do
  if [[ ! -e "$f" ]]; then
    echo "缺少文件: $f" >&2
    echo "请先: $(cd "$(dirname "$0")" && pwd)/download_weights.sh" >&2
    exit 1
  fi
done

echo "启动 sd-server :${PORT} (Qwen-Image-Edit)"
echo "  dit=$DIT"
echo "  llm=$LLM"
echo "  llm_vision=$LLM_VISION"
echo "  vae=$VAE"

CORS_ORIGINS="${CORS_ORIGINS:-http://host.docker.internal:7861,http://127.0.0.1:12003,http://localhost:12003,http://127.0.0.1:7861,http://localhost:7861}"

# Turbo 合并权重：模型卡要求 CFG=1.0、steps 4–16；2511 编辑需 qwen_image_zero_cond_t
exec "$SD_BIN" \
  --listen-ip "$HOST" \
  --listen-port "$PORT" \
  --cors-origins "$CORS_ORIGINS" \
  --diffusion-model "$DIT" \
  --llm "$LLM" \
  --llm_vision "$LLM_VISION" \
  --vae "$VAE" \
  --model-args qwen_image_zero_cond_t=true \
  --steps 4 \
  --cfg-scale 1.0 \
  --sampling-method euler \
  --flow-shift 3 \
  --attn-type off,diffusion=flash \
  --eager-load \
  "$@"
