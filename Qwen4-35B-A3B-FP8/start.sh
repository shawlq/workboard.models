#!/usr/bin/env bash
# 启动 Qwen/Qwen4-35B-A3B-FP8 到本地 vLLM :8003
# 说明：官方 FP8 权重；DGX Spark(GB10) 上 qwen4 镜像暂用 --kv-cache-dtype fp8
#       （NVFP4 QSA 需 nightly）。权重约 60GB；GPU 驻留约 39.7GB + host n-gram 约 20.5GB。

set -euo pipefail

CONTAINER_NAME="${CONTAINER_NAME:-vllm-qwen4-35b-a3b-fp8}"
HOST_HF_CACHE="${HOST_HF_CACHE:-/home/atom/.cache/huggingface}"
MODEL_DIR="${MODEL_DIR:-${HOST_HF_CACHE}/hub/Qwen4-35B-A3B-FP8}"
CONTAINER_MODEL_PATH="/root/.cache/huggingface/hub/Qwen4-35B-A3B-FP8"
SERVED_MODEL_NAME="${SERVED_MODEL_NAME:-Qwen/Qwen4-35B-A3B-FP8}"
# GB10: 官方 recipe 推荐 nightly 以启用 nvfp4；默认用 qwen4 镜像 + fp8 KV（更稳妥）
IMAGE="${IMAGE:-vllm/vllm-openai:qwen4}"
PORT="${PORT:-8003}"

# 统一内存机器：留 host 侧给 n-gram / 系统
MAX_MODEL_LEN="${MAX_MODEL_LEN:-auto}"
GPU_MEM_UTIL="${GPU_MEM_UTIL:-0.75}"
MAX_NUM_SEQS="${MAX_NUM_SEQS:-4}"
KV_CACHE_DTYPE="${KV_CACHE_DTYPE:-fp8}"

if [[ ! -f "${MODEL_DIR}/config.json" ]]; then
  echo "错误: 未找到模型目录 ${MODEL_DIR}" >&2
  echo "请先: HF_ENDPOINT=https://hf-mirror.com hf download Qwen/Qwen4-35B-A3B-FP8 --local-dir ${MODEL_DIR}" >&2
  exit 1
fi

shard_count=$(ls -1 "${MODEL_DIR}"/model-*-of-*.safetensors 2>/dev/null | wc -l)
# FP8 仓约 33 个 shard；允许略少以便兼容后续拆分变更，但至少应有主体权重
if [[ "${shard_count}" -lt 20 ]]; then
  echo "错误: safetensors 分片不完整 (${shard_count} 个)，请等待下载完成。" >&2
  exit 1
fi

if docker ps -a --format '{{.Names}}' | grep -qx "${CONTAINER_NAME}"; then
  echo "移除旧容器 ${CONTAINER_NAME} ..."
  docker rm -f "${CONTAINER_NAME}" >/dev/null
fi

MAX_LEN_ARGS=()
if [[ "${MAX_MODEL_LEN}" == "auto" ]]; then
  MAX_LEN_ARGS+=(--max-model-len auto)
else
  MAX_LEN_ARGS+=(--max-model-len "${MAX_MODEL_LEN}")
fi

echo "启动 ${CONTAINER_NAME} (port=${PORT}, max-model-len=${MAX_MODEL_LEN}, util=${GPU_MEM_UTIL}, kv=${KV_CACHE_DTYPE}) ..."
docker run -d \
  --name "${CONTAINER_NAME}" \
  --gpus all \
  --network host \
  --ipc host \
  --shm-size 16g \
  --restart unless-stopped \
  --security-opt label=disable \
  -e VLLM_USE_RUST_FRONTEND=1 \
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
  --enable-prefix-caching \
  --disable-flashinfer-autotune \
  --kv-cache-dtype "${KV_CACHE_DTYPE}" \
  --attention-config.indexer_kv_dtype fp8 \
  --gpu-memory-utilization "${GPU_MEM_UTIL}" \
  "${MAX_LEN_ARGS[@]}" \
  --max-num-seqs "${MAX_NUM_SEQS}" \
  --enable-auto-tool-choice \
  --tool-call-parser qwen4 \
  --reasoning-parser qwen4 \
  --speculative-config '{"method":"mtp","num_speculative_tokens":3,"index_share_for_mtp_iteration":true}'

echo "OpenAI 兼容接口: http://127.0.0.1:${PORT}/v1"
echo "served-model-name: ${SERVED_MODEL_NAME}"
echo "日志: docker logs -f ${CONTAINER_NAME}"
