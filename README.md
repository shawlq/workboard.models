# Workboard Models

各模型脚本自包含在对应目录；公共逻辑在 `comm/`。

```text
models/
├── comm/
│   ├── lib.sh                  # docker / pid / 互斥停启 公共函数
│   ├── mode_chat_image.sh
│   ├── mode_video.sh
│   ├── mode_status.sh
│   ├── configure_webui_mode.sh
│   ├── image_gateway.py        # :7862 → 当前 Image 或 Image Edit
│   └── image_gateway.sh
├── Qwen4-35B-A3B-FP8/
│   ├── service.sh              # start|stop|status（供 Home Board）:8003
│   ├── start.sh                # vLLM qwen4 镜像 + FP8 权重
│   └── download_weights.sh
├── Qwen3.6-35B-uncensored/
│   ├── service.sh              # start|stop|status（供 Home Board）
│   └── start.sh                # 实际拉起 vLLM 容器
├── Qwen3.5-9B-uncensored/
│   ├── service.sh
│   ├── start.sh
│   ├── webui_system_prompt.txt # WebUI 系统提示：视频约束 / 图像放开
│   ├── webui_description.txt   # WebUI 模型简介
│   └── apply_webui_prompt.sh   # 写入 open-webui 的 9B 模型 system / 简介
├── Qwen-Image-uncensored/
│   ├── service.sh
│   └── start.sh                # sd-server :7860
├── Qwen-Image-Edit-uncensored/
│   ├── service.sh              # start|stop|status（供 Home Board）:7861
│   ├── start.sh                # sd-server Qwen-Image-Edit-2511 GGUF
│   └── download_weights.sh
└── Sulphur3-uncensored/
    ├── service.sh
    ├── start.sh                # ComfyUI
    ├── setup.sh
    ├── download_weights.sh
    └── workflows/
```

`notes/scripts/launcher/` 与 `~/workdir/start_sd_server.sh` 仅保留兼容转发包装，请优先直接调用本目录脚本。
