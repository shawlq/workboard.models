#!/usr/bin/env bash
# 下载 ChrisColeTech/qwen-image-edit-uncensored-GGUF 到本机（不启动推理）
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
MODEL_DIR="${MODEL_DIR:-${ROOT}/models/qwen-image-edit-uncensored}"
REPO_ID="${REPO_ID:-ChrisColeTech/qwen-image-edit-uncensored-GGUF}"
# 直连 HF；若被墙可 export HF_ENDPOINT=https://hf-mirror.com
export HF_HUB_ENABLE_HF_TRANSFER="${HF_HUB_ENABLE_HF_TRANSFER:-0}"

mkdir -p "${MODEL_DIR}"
command -v hf >/dev/null || { echo "need huggingface-cli (hf)" >&2; exit 1; }

need() {
  local f="$1" min_bytes="${2:-1000000}"
  if [[ -f "$f" ]]; then
    local sz
    sz=$(stat -c%s "$f" 2>/dev/null || echo 0)
    if [[ "$sz" -ge "$min_bytes" ]]; then
      echo "OK exists $(numfmt --to=iec "$sz" 2>/dev/null || echo "$sz") $f"
      return 1
    fi
  fi
  return 0
}

echo "下载 ${REPO_ID} → ${MODEL_DIR}"

echo "==> Transformer Q4_K_M（默认启动权重，约 11.7G）"
if need "${MODEL_DIR}/split/diffusion_models/qwen-image-edit-2511-uncensored-Q4_K_M.gguf" 10000000000; then
  hf download "${REPO_ID}" split/diffusion_models/qwen-image-edit-2511-uncensored-Q4_K_M.gguf --local-dir "${MODEL_DIR}"
fi

echo "==> Transformer Q6_K（约 16.8G）"
if need "${MODEL_DIR}/split/diffusion_models/qwen-image-edit-2511-uncensored-Q6_K.gguf" 15000000000; then
  hf download "${REPO_ID}" split/diffusion_models/qwen-image-edit-2511-uncensored-Q6_K.gguf --local-dir "${MODEL_DIR}"
fi

echo "==> Transformer Q8_0（约 21.7G）"
if need "${MODEL_DIR}/split/diffusion_models/qwen-image-edit-2511-uncensored-Q8_0.gguf" 20000000000; then
  hf download "${REPO_ID}" split/diffusion_models/qwen-image-edit-2511-uncensored-Q8_0.gguf --local-dir "${MODEL_DIR}"
fi

echo "==> Text encoder Qwen2.5-VL-7B q4_0"
if need "${MODEL_DIR}/split/text_encoders/Qwen2.5-VL-7B-Instruct-q4_0.gguf" 4000000000; then
  hf download "${REPO_ID}" split/text_encoders/Qwen2.5-VL-7B-Instruct-q4_0.gguf --local-dir "${MODEL_DIR}"
fi

echo "==> mmproj f16"
if need "${MODEL_DIR}/split/text_encoders/Qwen2.5-VL-7B-Instruct-mmproj-f16.gguf" 1000000000; then
  hf download "${REPO_ID}" split/text_encoders/Qwen2.5-VL-7B-Instruct-mmproj-f16.gguf --local-dir "${MODEL_DIR}"
fi

echo "==> VAE"
if need "${MODEL_DIR}/split/vae/qwen_image_vae.safetensors" 200000000; then
  hf download "${REPO_ID}" split/vae/qwen_image_vae.safetensors --local-dir "${MODEL_DIR}"
fi

echo "==> README / workflow"
hf download "${REPO_ID}" README.md --local-dir "${MODEL_DIR}" || true
hf download "${REPO_ID}" workflow_example/qwen_image_edit_nsfw.json --local-dir "${MODEL_DIR}" || true

echo "完成:"
du -sh "${MODEL_DIR}"
ls -lh "${MODEL_DIR}/split/diffusion_models" "${MODEL_DIR}/split/text_encoders" "${MODEL_DIR}/split/vae"
