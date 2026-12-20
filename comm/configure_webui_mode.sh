#!/usr/bin/env bash
# 按推理模式写入 Open WebUI 图像/视频连接配置（volume open-webui / webui.db）
# 用法: configure_webui_mode.sh video|chat_image
set -euo pipefail

MODE="${1:-}"
if [[ "$MODE" != "video" && "$MODE" != "chat_image" ]]; then
  echo "用法: $0 video|chat_image" >&2
  exit 2
fi

ROOT="${ROOT:-/home/atom}"
MODELS="${MODELS:-${ROOT}/workdir/workboard/models}"
COMM="${COMM:-${MODELS}/comm}"
CONTAINER_NAME="${CONTAINER_NAME:-open-webui}"
COMFY_URL="${COMFY_URL:-http://host.docker.internal:8188}"
# 聊天模型 / WebUI 始终打到网关 :7862，由网关转发到当前 Image(:7860) 或 Edit(:7861)
SD_URL="${SD_URL:-http://host.docker.internal:7862/v1}"
IMAGE_GATEWAY="${IMAGE_GATEWAY:-${COMM}/image_gateway.sh}"
VIDEO_CONN_ID="${VIDEO_CONN_ID:-sulphur3-comfy}"
IMAGE_CONN_ID="${IMAGE_CONN_ID:-3237b39e-199a-45b1-97f9-fcbc6b3b2e3f}"
WORKFLOW_FILE="${WORKFLOW_FILE:-${MODELS}/Sulphur3-uncensored/workflows/sulphur3_webui_video_api.json}"
PAYLOAD_HOST="${PAYLOAD_HOST:-/tmp/openwebui-mode-config.$$.json}"
PAYLOAD_CTR="/tmp/openwebui-mode-config.json"

if [[ -x "$IMAGE_GATEWAY" ]] || [[ -f "$IMAGE_GATEWAY" ]]; then
  bash "$IMAGE_GATEWAY" start || echo "警告: 图像网关启动失败" >&2
fi

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER_NAME"; then
  echo "警告: 容器 ${CONTAINER_NAME} 未运行，跳过 WebUI 配置" >&2
  exit 0
fi

if [[ ! -f "$WORKFLOW_FILE" ]]; then
  echo "错误: 找不到工作流 ${WORKFLOW_FILE}" >&2
  exit 1
fi

python3 - "$MODE" "$WORKFLOW_FILE" "$COMFY_URL" "$SD_URL" "$VIDEO_CONN_ID" "$IMAGE_CONN_ID" "$PAYLOAD_HOST" <<'PY'
import json, sys
mode, wf_path, comfy_url, sd_url, video_id, image_id, out_path = sys.argv[1:8]
with open(wf_path, "r", encoding="utf-8") as f:
    workflow = json.load(f)

video_conn = {
    "id": video_id,
    "name": "Sulphur-3 ComfyUI",
    "type": "comfyui",
    "url": comfy_url.rstrip("/"),
    "key": "",
    "config": {
        "enable": True,
        "model_ids": [],
        "access_grants": [
            {"principal_type": "user", "principal_id": "*", "permission": "read"}
        ],
        "provider": "",
        "auth_type": "none",
        "headers": {},
        # Default landscape. Width/height ARE mapped, but videos.py whitelist-clamps to:
        # 864x480 (横屏), 480x864 (手机/竖屏), 640x640 (方形). Prompt hints like
        # 「手机/竖屏」force portrait. Raw 1080p from the LLM is remapped, not used.
        # Duration IS mapped via length: prompt/tool `seconds` (default 15 → 361 frames).
        "size": "864x480",
        "seconds": 15,
        "api_version": "",
        "params": {},
        "workflow": json.dumps(workflow, ensure_ascii=False, separators=(",", ":")),
        # Image → LoadImage 135 → ResizeAndPadImage 136 (letterbox) → 131.first_frame
        # (patch wires 136 only when a starting image is present; keeps pure t2v otherwise).
        "nodes": [
            {"type": "prompt", "key": "prompt", "node_ids": ["131"]},
            {"type": "width", "key": "width", "node_ids": ["131"]},
            {"type": "height", "key": "height", "node_ids": ["131"]},
            {"type": "width", "key": "target_width", "node_ids": ["136"]},
            {"type": "height", "key": "target_height", "node_ids": ["136"]},
            {"type": "length", "key": "length", "node_ids": ["131"]},
            {"type": "seed", "key": "noise_seed", "node_ids": ["129"]},
            {"type": "image", "key": "image", "node_ids": ["135"]},
        ],
        "fps": 24.0,
    },
}

image_conn = {
    "id": image_id,
    "name": "sd-cpp-local",
    "type": "openai",
    "url": sd_url.rstrip("/"),
    "key": "sk-local",
    "config": {
        "enable": True,
        "capabilities": {"image_generation": True, "image_edit": True},
        "model_ids": ["sd-cpp-local"],
        "access_grants": [
            {"principal_type": "user", "principal_id": "*", "permission": "read"}
        ],
        "auth_type": "bearer",
        "headers": {},
        "size": "1024x1024",
        "edit_size": "1024x1024",
        "steps": 8,
        "api_version": "",
        "params": {},
        "endpoint_method": "",
        "workflow": "",
        "nodes": [],
        "edit_workflow": "",
        "edit_nodes": [],
    },
}

updates = {
    "video_generation.enable": True,
    "videos.connections": [video_conn],
    "video_generation.default_model": f"{video_id}:",
    "image_generation.enable": True,
    "images.connections": [image_conn],
    "image_generation.default_model": f"{image_id}:sd-cpp-local",
    "image_generation.engine": "openai",
    "image_generation.openai.api_base_url": sd_url.rstrip("/"),
    "image_generation.openai.api_key": "sk-local",
    "image_generation.model": "sd-cpp-local",
    "images.edit.enable": True,
    "images.edit.engine": "openai",
    "images.edit.model": "sd-cpp-local",
    "images.edit.size": "1024x1024",
    "images.edit.openai.api_base_url": sd_url.rstrip("/"),
    "images.edit.openai.api_key": "sk-local",
    "images.edit.default_model": f"{image_id}:sd-cpp-local",
}

# chat_image 时仍保留视频连接，方便下次切回；video 时保留图像连接。
# 仅按模式强调默认能力开关（两者都保持 enable，后端互斥由 mode_*.sh 保证）。
updates["_mode"] = mode

with open(out_path, "w", encoding="utf-8") as f:
    json.dump(updates, f, ensure_ascii=False)
print(f"payload -> {out_path} ({mode})")
PY

docker cp "$PAYLOAD_HOST" "${CONTAINER_NAME}:${PAYLOAD_CTR}"
rm -f "$PAYLOAD_HOST"

docker exec -i "$CONTAINER_NAME" python - "$PAYLOAD_CTR" <<'PY'
import json, sqlite3, sys, time

payload_path = sys.argv[1]
with open(payload_path, "r", encoding="utf-8") as f:
    updates = json.load(f)
mode = updates.pop("_mode", "")

db = "/app/backend/data/webui.db"
con = sqlite3.connect(db, timeout=30)
con.execute("PRAGMA busy_timeout=30000")
cur = con.cursor()
now = int(time.time())

# merge features.video_generation into user.permissions
row = cur.execute("SELECT value FROM config WHERE key='user.permissions'").fetchone()
perms = {}
if row and row[0]:
    perms = json.loads(row[0]) if isinstance(row[0], str) else row[0]
features = perms.setdefault("features", {})
features["video_generation"] = True
features["image_generation"] = True
updates["user.permissions"] = perms

# Chat backends here are text-only vLLM. Keep vision=true so the UI can attach
# a reference image, but do not send image parts to /v1/chat/completions.
# Qwen4 / Qwen3.6 / Qwen3.5-9B 都打开图像生成，切换 Image 与 Image Edit 时模型侧无感。
CHAT_IMAGE_MODELS = [
    "Qwen/Qwen4-35B-A3B-FP8",
    "HauhauCS/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive",
    "HauhauCS/Qwen3.5-9B-Uncensored-HauhauCS-Aggressive",
]
admin = cur.execute("SELECT id FROM user WHERE role='admin' ORDER BY created_at LIMIT 1").fetchone()
admin_id = admin[0] if admin else None
existing = {row[0]: row[1] for row in cur.execute("SELECT id, meta FROM model").fetchall()}

def _enable_image_caps(meta):
    meta = json.loads(meta) if meta else {}
    caps = meta.setdefault("capabilities", {})
    caps["vision"] = True
    caps["file_upload"] = True
    caps["image_generation"] = True
    caps["llm_vision"] = False
    meta["capabilities"] = caps
    return meta

for model_id, meta_raw in existing.items():
    meta = _enable_image_caps(meta_raw)
    cur.execute(
        "UPDATE model SET meta=?, updated_at=? WHERE id=?",
        (json.dumps(meta, ensure_ascii=False), now, model_id),
    )

if admin_id:
    for model_id in CHAT_IMAGE_MODELS:
        if model_id in existing:
            continue
        meta = _enable_image_caps({})
        cur.execute(
            "INSERT INTO model(id, user_id, base_model_id, name, meta, params, created_at, updated_at, is_active)"
            " VALUES(?, ?, NULL, ?, ?, ?, ?, ?, 1)",
            (
                model_id,
                admin_id,
                model_id,
                json.dumps(meta, ensure_ascii=False),
                json.dumps({}, ensure_ascii=False),
                now,
                now,
            ),
        )

for key, value in updates.items():
    # SQLite JSON column: store JSON text
    cur.execute(
        "INSERT INTO config(key, value, updated_at) VALUES(?, json(?), ?)"
        " ON CONFLICT(key) DO UPDATE SET value=excluded.value, updated_at=excluded.updated_at",
        (key, json.dumps(value, ensure_ascii=False), now),
    )

con.commit()
con.close()

# verify
con = sqlite3.connect(db)
cur = con.cursor()
vc = cur.execute("SELECT value FROM config WHERE key='videos.connections'").fetchone()
ve = cur.execute("SELECT value FROM config WHERE key='video_generation.enable'").fetchone()
dm = cur.execute("SELECT value FROM config WHERE key='video_generation.default_model'").fetchone()
ic = cur.execute("SELECT value FROM config WHERE key='images.connections'").fetchone()
ie = cur.execute("SELECT value FROM config WHERE key='images.edit.enable'").fetchone()
ied = cur.execute("SELECT value FROM config WHERE key='images.edit.default_model'").fetchone()
con.close()

vc_obj = json.loads(vc[0]) if vc and vc[0] else []
ic_obj = json.loads(ic[0]) if ic and ic[0] else []
if isinstance(ic_obj, str):
    ic_obj = json.loads(ic_obj)
caps = ((ic_obj[0].get("config") or {}).get("capabilities") if ic_obj else None)
print(f"OK: mode={mode} video_enable={ve[0] if ve else None} default={dm[0] if dm else None}")
print(f"  videos.connections={len(vc_obj)} id={(vc_obj[0].get('id') if vc_obj else None)}")
print(f"  images.connections={'yes' if ic and ic[0] else 'no'} caps={caps}")
print(f"  images.edit.enable={ie[0] if ie else None} default={ied[0] if ied else None}")
PY

echo "==> [configure_webui_mode] ${MODE} 已写入 Open WebUI"
