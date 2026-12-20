#!/usr/bin/env bash
# 下载 Qwen/Qwen4-35B-A3B-FP8 到本机 HF 缓存（不启动推理）
set -euo pipefail

HOST_HF_CACHE="${HOST_HF_CACHE:-/home/atom/.cache/huggingface}"
MODEL_DIR="${MODEL_DIR:-${HOST_HF_CACHE}/hub/Qwen4-35B-A3B-FP8}"
HF_ENDPOINT="${HF_ENDPOINT:-https://hf-mirror.com}"
REPO_ID="${REPO_ID:-Qwen/Qwen4-35B-A3B-FP8}"

mkdir -p "${MODEL_DIR}"
echo "下载 ${REPO_ID} → ${MODEL_DIR} (endpoint=${HF_ENDPOINT})"
HF_ENDPOINT="${HF_ENDPOINT}" hf download "${REPO_ID}" --local-dir "${MODEL_DIR}"

if [[ ! -f "${MODEL_DIR}/config.json" ]]; then
  echo "错误: 下载后缺少 config.json" >&2
  exit 1
fi

shard_count=$(ls -1 "${MODEL_DIR}"/model-*-of-*.safetensors 2>/dev/null | wc -l)
echo "完成: config.json ok, safetensors shards=${shard_count}"
du -sh "${MODEL_DIR}"
