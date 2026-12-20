#!/usr/bin/env bash
# 打印当前本地推理模式与关键端口存活状态
set -euo pipefail

check() {
  local name="$1" url="$2"
  if curl -sf --max-time 3 "$url" >/dev/null 2>&1; then
    printf '  %-12s UP    %s\n' "$name" "$url"
    return 0
  else
    printf '  %-12s DOWN  %s\n' "$name" "$url"
    return 1
  fi
}

vllm=0; vllm9b=0; vllm4=0; sd=0; sd_edit=0; comfy=0; webui=0
check vLLM    'http://127.0.0.1:8000/v1/models' && vllm=1 || true
check vLLM-9B 'http://127.0.0.1:8002/v1/models' && vllm9b=1 || true
check vLLM-Q4 'http://127.0.0.1:8003/v1/models' && vllm4=1 || true
check sd-server 'http://127.0.0.1:7860/v1/models' && sd=1 || true
check sd-edit 'http://127.0.0.1:7861/v1/models' && sd_edit=1 || true
check sd-gateway 'http://127.0.0.1:7862/health' || true
check ComfyUI 'http://127.0.0.1:8188/system_stats' && comfy=1 || true
check WebUI   'http://127.0.0.1:12003/api/config' && webui=1 || true

echo
if [[ "$vllm" -eq 1 && "$vllm4" -eq 1 ]]; then
  echo "模式: CONFLICT（Qwen3.6 与 Qwen4 同时在跑，可能 OOM）"
elif [[ "$vllm" -eq 1 || "$sd" -eq 1 || "$sd_edit" -eq 1 ]] && [[ "$comfy" -eq 1 ]]; then
  echo "模式: CONFLICT（chat_image 与 video 后端同时在跑，可能 OOM）"
elif [[ "$sd" -eq 1 && "$sd_edit" -eq 1 ]]; then
  echo "模式: CONFLICT（Qwen-Image 与 Qwen-Image-Edit 同时在跑，可能 OOM）"
elif [[ "$vllm4" -eq 1 ]] && [[ "$comfy" -eq 1 ]]; then
  echo "模式: CONFLICT（Qwen4 与 video 后端同时在跑，可能 OOM）"
elif [[ "$vllm4" -eq 1 ]]; then
  echo "模式: qwen4（Qwen4-35B-A3B-FP8 :8003）"
elif [[ "$vllm" -eq 1 || "$sd" -eq 1 || "$sd_edit" -eq 1 ]]; then
  echo "模式: chat_image（Qwen3.6 + Qwen-Image / Edit）"
elif [[ "$comfy" -eq 1 ]]; then
  echo "模式: video（Sulphur-3 / ComfyUI）"
else
  echo "模式: idle（仅 WebUI 或其他；本机大模型未起）"
fi
[[ "$vllm9b" -eq 1 ]] && echo "附注: 本机 Qwen3.5-9B (:8002) 在线（可与 video 并存）"
[[ "$webui" -eq 1 ]] || echo "警告: Open WebUI 未运行"
free -h | awk '/^内存|^Mem/{print "内存:", $0}'
