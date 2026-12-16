#!/usr/bin/env bash
# 在 DGX Spark (GB10 / aarch64 / CUDA 13 / sm_121) 安装 ComfyUI + MiniMax-H3 配套 + Sulphur-3 软链
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
BASE="${BASE:-${ROOT}/comfyui-h3}"
COMFY="${COMFY:-${BASE}/ComfyUI}"
MODELS_H3="${MODELS_H3:-${ROOT}/models/minimax-h3}"
MODELS_S3="${MODELS_S3:-${ROOT}/models/sulphur-3}"

command -v uv >/dev/null || { echo "need uv"; exit 1; }

mkdir -p "$BASE" "$MODELS_H3" "$MODELS_S3"

# --- ComfyUI source ---
if [[ ! -f "${COMFY}/main.py" ]]; then
  echo "==> 获取 ComfyUI 源码"
  mkdir -p "$BASE"
  cd "$BASE"
  if [[ -f comfyui.tar.gz ]] && tar tzf comfyui.tar.gz >/dev/null 2>&1; then
    rm -rf ComfyUI-tmp
    mkdir ComfyUI-tmp
    tar xzf comfyui.tar.gz -C ComfyUI-tmp --strip-components=1
    mv ComfyUI-tmp ComfyUI
  else
    echo "下载 ComfyUI tarball..."
    curl -L --retry 8 --retry-delay 3 -o comfyui.tar.gz \
      'https://codeload.github.com/comfyanonymous/ComfyUI/tar.gz/refs/heads/master'
    rm -rf ComfyUI-tmp
    mkdir ComfyUI-tmp
    tar xzf comfyui.tar.gz -C ComfyUI-tmp --strip-components=1
    mv ComfyUI-tmp ComfyUI
  fi
fi

cd "$COMFY"

# --- venv + torch cu130 ---
if [[ ! -x .venv/bin/python ]]; then
  echo "==> 创建 venv + 安装 torch cu130"
  uv venv --python 3.12 .venv
  uv pip install --python .venv/bin/python \
    --index-url https://download.pytorch.org/whl/cu130 \
    torch torchvision torchaudio
  uv pip install --python .venv/bin/python -r requirements.txt
  uv pip install --python .venv/bin/python huggingface_hub
fi

# verify CUDA
.venv/bin/python - <<'PY'
import torch
print("torch", torch.__version__, "cuda", torch.cuda.is_available(), "device", torch.cuda.get_device_name(0) if torch.cuda.is_available() else None)
assert torch.cuda.is_available(), "CUDA not available"
PY

# --- Turbo custom node ---
if [[ ! -d custom_nodes/ComfyUI-MiniMax-H3-Turbo ]]; then
  echo "==> 安装 ComfyUI-MiniMax-H3-Turbo"
  cd custom_nodes
  if [[ -f "${BASE}/turbo.tar.gz" ]] && tar tzf "${BASE}/turbo.tar.gz" >/dev/null 2>&1; then
    mkdir -p ComfyUI-MiniMax-H3-Turbo
    tar xzf "${BASE}/turbo.tar.gz" -C ComfyUI-MiniMax-H3-Turbo --strip-components=1
  else
    curl -L --retry 8 -o /tmp/turbo.tar.gz \
      'https://codeload.github.com/Larryvrh/ComfyUI-MiniMax-H3-Turbo/tar.gz/refs/heads/main'
    mkdir -p ComfyUI-MiniMax-H3-Turbo
    tar xzf /tmp/turbo.tar.gz -C ComfyUI-MiniMax-H3-Turbo --strip-components=1
  fi
  cd "$COMFY"
fi

# --- model dirs + symlinks ---
echo "==> 链接权重到 ComfyUI/models"
mkdir -p models/diffusion_models models/text_encoders models/vae models/loras models/embeddings

link_if() {
  local src="$1" dst="$2"
  if [[ -e "$src" ]]; then
    ln -sfn "$src" "$dst"
    echo "  link $dst -> $src"
  else
    echo "  SKIP missing $src"
  fi
}

# Sulphur DiT (prefer s3.safetensors)
link_if "${MODELS_S3}/s3.safetensors" models/diffusion_models/s3.safetensors
# Fallback / bench: pruned int8 H3
link_if "${MODELS_H3}/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors" \
  models/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors
# Also accept flat layout under minimax-h3/
link_if "${MODELS_H3}/minimax_h3_fl2va_pruned_int8_convrot.safetensors" \
  models/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors

# Text encoder
link_if "${MODELS_H3}/text_encoders/qwen3vl_32b_minimax_h3_int8_convrot.safetensors" \
  models/text_encoders/qwen3vl_32b_minimax_h3_int8_convrot.safetensors
link_if "${MODELS_H3}/qwen3vl_32b_minimax_h3_int8_convrot.safetensors" \
  models/text_encoders/qwen3vl_32b_minimax_h3_int8_convrot.safetensors
link_if "${MODELS_H3}/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors" \
  models/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors
link_if "${MODELS_H3}/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors" \
  models/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors

# VAEs
link_if "${MODELS_H3}/vae/minimax_h3_video_vae_fp16.safetensors" \
  models/vae/minimax_h3_video_vae_fp16.safetensors
link_if "${MODELS_H3}/vae/minimax_h3_audio_vae_fp32.safetensors" \
  models/vae/minimax_h3_audio_vae_fp32.safetensors

# Turbo LoRA
link_if "${MODELS_H3}/loras/minimax_h3_turbo_v4_step600_ema.safetensors" \
  models/loras/minimax_h3_turbo_v4_step600_ema.safetensors
link_if "${MODELS_H3}/loras/minimax_h3_turbo_v4_step600_ema.safetensors" \
  models/loras/minimax_h3_turbo_v4_step600_ema.safetensors

# GGUF optional
shopt -s nullglob
for g in "${MODELS_S3}"/*.gguf; do
  link_if "$g" "models/diffusion_models/$(basename "$g")"
done
shopt -u nullglob

mkdir -p user/default/workflows
if [[ -d "${BASE}/workflows" ]]; then
  cp -n "${BASE}/workflows/"*.json user/default/workflows/ 2>/dev/null || true
fi
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WF_SRC="${WF_SRC:-${SCRIPT_DIR}/workflows}"
if [[ -d "$WF_SRC" ]]; then
  cp -n "${WF_SRC}/"*.json user/default/workflows/ 2>/dev/null || true
fi

echo
echo "Done. 缺权重时运行: bash ${SCRIPT_DIR}/download_weights.sh"
echo "启动: ${SCRIPT_DIR}/service.sh start"
