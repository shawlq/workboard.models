#!/usr/bin/env bash
# 启动 Qwen3.5-9B HauhauCS Aggressive（safetensors）到本地 vLLM :8002
# 说明：用户指定的 TheCluster/...-MLX-mxfp4 仅适用于 Apple MLX，DGX Spark(GB10) 无法加载；
#       此处使用同源 GitMylo safetensors 重建版，供 vLLM / Open WebUI。
# 端口用 8002，可与 Sulphur(ComfyUI:8188) 并存；mode_video 不会停此容器。

set -euo pipefail

CONTAINER_NAME="${CONTAINER_NAME:-vllm-qwen35-9b-hauhau-uncensored}"
HOST_HF_CACHE="${HOST_HF_CACHE:-/home/atom/.cache/huggingface}"
MODEL_DIR="${MODEL_DIR:-${HOST_HF_CACHE}/hub/Qwen3.5-9B-Uncensored-HauhauCS-Aggressive-safetensors}"
CONTAINER_MODEL_PATH="/root/.cache/huggingface/hub/Qwen3.5-9B-Uncensored-HauhauCS-Aggressive-safetensors"
SERVED_MODEL_NAME="${SERVED_MODEL_NAME:-HauhauCS/Qwen3.5-9B-Uncensored-HauhauCS-Aggressive}"
IMAGE="${IMAGE:-vllm/vllm-openai:v0.28.0}"
PORT="${PORT:-8002}"

# BF16 约 18GB。与 Qwen3.6 共存时收紧 KV：util 0.18、上下文 32k、并发 2。
MAX_MODEL_LEN="${MAX_MODEL_LEN:-32768}"
GPU_MEM_UTIL="${GPU_MEM_UTIL:-0.18}"
MAX_NUM_SEQS="${MAX_NUM_SEQS:-2}"

if [[ ! -f "${MODEL_DIR}/config.json" ]]; then
  echo "错误: 未找到模型目录 ${MODEL_DIR}" >&2
  echo "请先: HF_ENDPOINT=https://hf-mirror.com hf download GitMylo/Qwen3.5-9B-Uncensored-HauhauCS-Aggressive-safetensors --local-dir ${MODEL_DIR}" >&2
  exit 1
fi

shard_count=$(ls -1 "${MODEL_DIR}"/model-*-of-*.safetensors 2>/dev/null | wc -l)
if [[ "${shard_count}" -lt 4 ]]; then
  if [[ ! -f "${MODEL_DIR}/model.safetensors" ]]; then
    echo "错误: safetensors 不完整 (${shard_count}/4)，请等待下载完成。" >&2
    exit 1
  fi
fi

if docker ps -a --format '{{.Names}}' | grep -qx "${CONTAINER_NAME}"; then
  echo "移除旧容器 ${CONTAINER_NAME} ..."
  docker rm -f "${CONTAINER_NAME}" >/dev/null
fi

echo "启动 ${CONTAINER_NAME} (port=${PORT}, max-model-len=${MAX_MODEL_LEN}, util=${GPU_MEM_UTIL}) ..."
docker run -d \
  --name "${CONTAINER_NAME}" \
  --gpus all \
  --network host \
  --ipc host \
  --shm-size 16g \
  --restart unless-stopped \
  --security-opt label=disable \
  -e HF_HOME=/root/.cache/huggingface \
  -e HUGGINGFACE_HUB_CACHE=/root/.cache/huggingface/hub \
  -e HF_HUB_OFFLINE=1 \
  -e TRANSFORMERS_OFFLINE=1 \
  -e HF_ENDPOINT=https://hf-mirror.com \
  -v "${HOST_HF_CACHE}:/root/.cache/huggingface" \
  "${IMAGE}" \
  "${CONTAINER_MODEL_PATH}" \
  --host 0.0.0.0 \
  --port "${PORT}" \
  --served-model-name "${SERVED_MODEL_NAME}" \
  --trust-remote-code \
  --tensor-parallel-size 1 \
  --dtype bfloat16 \
  --kv-cache-dtype fp8 \
  --gpu-memory-utilization "${GPU_MEM_UTIL}" \
  --max-model-len "${MAX_MODEL_LEN}" \
  --max-num-seqs "${MAX_NUM_SEQS}" \
  --max-num-batched-tokens 8192 \
  --enable-chunked-prefill \
  --async-scheduling \
  --enable-prefix-caching \
  --language-model-only \
  --default-chat-template-kwargs '{"enable_thinking": false}' \
  --reasoning-parser qwen3 \
  --enable-auto-tool-choice \
  --tool-call-parser qwen3_xml

echo "OpenAI 兼容接口: http://127.0.0.1:${PORT}/v1"
echo "served-model-name: ${SERVED_MODEL_NAME}"
echo "日志: docker logs -f ${CONTAINER_NAME}"
