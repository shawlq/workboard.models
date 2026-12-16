#!/usr/bin/env bash
# 下载 Sulphur-3 + MiniMax-H3 配套权重（可断点续传）
set -euo pipefail

ROOT="${ROOT:-/home/atom}"
H3="${H3:-${ROOT}/models/minimax-h3}"
S3="${S3:-${ROOT}/models/sulphur-3}"
# 直连 HF；若被墙可 export HF_ENDPOINT=https://hf-mirror.com
export HF_HUB_ENABLE_HF_TRANSFER="${HF_HUB_ENABLE_HF_TRANSFER:-0}"

mkdir -p "$H3" "$S3"
command -v hf >/dev/null || { echo "need huggingface-cli (hf)"; exit 1; }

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

echo "==> Audio VAE"
if need "${H3}/vae/minimax_h3_audio_vae_fp32.safetensors" 500000000; then
  hf download Comfy-Org/MiniMax-H3 vae/minimax_h3_audio_vae_fp32.safetensors --local-dir "$H3"
fi

echo "==> Text encoder INT8 convrot (preferred over NVFP4)"
if need "${H3}/text_encoders/qwen3vl_32b_minimax_h3_int8_convrot.safetensors" 15000000000; then
  hf download Comfy-Org/MiniMax-H3 \
    text_encoders/qwen3vl_32b_minimax_h3_int8_convrot.safetensors --local-dir "$H3"
fi

echo "==> Text encoder NVFP4 (~15.7G, optional fallback)"
if need "${H3}/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors" 10000000000; then
  hf download Comfy-Org/MiniMax-H3 \
    text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors --local-dir "$H3"
fi

echo "==> Video VAE FP16 (~5G)"
if need "${H3}/vae/minimax_h3_video_vae_fp16.safetensors" 4000000000; then
  hf download Comfy-Org/MiniMax-H3 vae/minimax_h3_video_vae_fp16.safetensors --local-dir "$H3"
fi

echo "==> Turbo LoRA"
if need "${H3}/loras/minimax_h3_turbo_v4_step600_ema.safetensors" 500000000; then
  mkdir -p "${H3}/loras"
  hf download larryvrh/MiniMax-H3-Turbo-Lora \
    minimax_h3_turbo_v4_step600_ema.safetensors --local-dir "${H3}/loras"
fi

# DiT: prefer full Sulphur s3; optional GGUF via SULPHUR_VARIANT=gguf
VARIANT="${SULPHUR_VARIANT:-s3}"
if [[ "$VARIANT" == "gguf" ]]; then
  echo "==> Sulphur-3 GGUF Q4_K_M (~11.6G)"
  if need "${S3}/Sulphur-3-Q4_K_M.gguf" 10000000000; then
    hf download Abiray/Sulphur-3-GGUF Sulphur-3-Q4_K_M.gguf --local-dir "$S3"
  fi
else
  echo "==> Sulphur-3 s3.safetensors (~40G)"
  if need "${S3}/s3.safetensors" 30000000000; then
    hf download SulphurAI/Sulphur-3 s3.safetensors --local-dir "$S3"
  fi
fi

# Optional fallback DiT for smoke without Sulphur
if [[ "${DOWNLOAD_H3_INT8:-0}" == "1" ]]; then
  echo "==> H3 pruned int8 (optional smoke)"
  if need "${H3}/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors" 15000000000; then
    hf download Comfy-Org/MiniMax-H3 \
      diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors --local-dir "$H3"
  fi
fi

echo "全部检查完成。"
du -sh "$H3" "$S3"
