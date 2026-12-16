#!/usr/bin/env bash
# Qwen-Image-2.1-Turbo Uncensored via stable-diffusion.cpp sd-server
# Open WebUI: Settings → Images → OpenAI compatible → http://host.docker.internal:7860/v1
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
SD_BIN="${SD_BIN:-${ROOT}/sd-cpp/build/bin/sd-server}"
MODEL_DIR="${MODEL_DIR:-${ROOT}/models/qwen-image-2.1-turbo}"
HOST="${HOST:-0.0.0.0}"
PORT="${PORT:-7860}"

DIT="${DIT:-${MODEL_DIR}/Qwen-Image-2.1-Turbo-Q8_0.gguf}"
LLM="${LLM:-${MODEL_DIR}/Qwen-Image-2.1-Turbo-Uncensored-Q8_0.gguf}"
VAE="${VAE:-${MODEL_DIR}/qwen_image_2.1_vae_bf16.safetensors}"

# Turbo distilled schedule (must match AtomicChat / Qwen Turbo)
SIGMAS="${SIGMAS:-1.0,0.978453,0.95418,0.926626,0.89508,0.845148,0.704534,0.414568,0.0}"

for f in "$SD_BIN" "$DIT" "$LLM" "$VAE"; do
  if [[ ! -e "$f" ]]; then
    echo "缺少文件: $f" >&2
    exit 1
  fi
done

echo "启动 sd-server :${PORT}"
echo "  dit=$DIT"
echo "  llm=$LLM (uncensored)"
echo "  vae=$VAE"

# Allow Open WebUI (docker Host: host.docker.internal) and local browser origins
CORS_ORIGINS="${CORS_ORIGINS:-http://host.docker.internal:7860,http://127.0.0.1:12003,http://localhost:12003,http://127.0.0.1:7860,http://localhost:7860}"

exec "$SD_BIN" \
  --listen-ip "$HOST" \
  --listen-port "$PORT" \
  --cors-origins "$CORS_ORIGINS" \
  --diffusion-model "$DIT" \
  --llm "$LLM" \
  --vae "$VAE" \
  --steps 8 \
  --cfg-scale 1.0 \
  --sampling-method euler \
  --sigmas "$SIGMAS" \
  --attn-type off,diffusion=flash \
  --eager-load \
  "$@"
