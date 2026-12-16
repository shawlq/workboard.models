# Workboard Models

各模型脚本自包含在对应目录；公共逻辑在 `comm/`。

```text
models/
├── comm/
│   ├── lib.sh                  # docker / pid / 互斥停启 公共函数
│   ├── mode_chat_image.sh
│   ├── mode_video.sh
│   ├── mode_status.sh
│   └── configure_webui_mode.sh
├── Qwen3.6-35B-uncensored/
│   ├── service.sh              # start|stop|status（供 Home Board）
│   └── start.sh                # 实际拉起 vLLM 容器
├── Qwen3.5-9B-uncensored/
│   ├── service.sh
│   └── start.sh
├── Qwen-Image-uncensored/
│   ├── service.sh
│   └── start.sh                # sd-server
└── Sulphur3-uncensored/
    ├── service.sh
    ├── start.sh                # ComfyUI
    ├── setup.sh
    ├── download_weights.sh
    └── workflows/
```

`notes/scripts/launcher/` 与 `~/workdir/start_sd_server.sh` 仅保留兼容转发包装，请优先直接调用本目录脚本。
