#!/usr/bin/env bash
# 把本目录 webui_system_prompt.txt / webui_description.txt 写入 Open WebUI 中 Qwen3.5-9B
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
PROMPT_FILE="${PROMPT_FILE:-${ROOT}/webui_system_prompt.txt}"
DESC_FILE="${DESC_FILE:-${ROOT}/webui_description.txt}"
CONTAINER_NAME="${CONTAINER_NAME:-open-webui}"
MODEL_ID="${MODEL_ID:-HauhauCS/Qwen3.5-9B-Uncensored-HauhauCS-Aggressive}"
CTR_PROMPT="/tmp/qwen35_9b_system_prompt.txt"
CTR_DESC="/tmp/qwen35_9b_description.txt"

if [[ ! -f "${PROMPT_FILE}" ]]; then
  echo "错误: 找不到 ${PROMPT_FILE}" >&2
  exit 1
fi
if [[ ! -f "${DESC_FILE}" ]]; then
  echo "错误: 找不到 ${DESC_FILE}" >&2
  exit 1
fi

if ! docker ps --format '{{.Names}}' | grep -qx "${CONTAINER_NAME}"; then
  echo "错误: 容器 ${CONTAINER_NAME} 未运行" >&2
  exit 1
fi

docker cp "${PROMPT_FILE}" "${CONTAINER_NAME}:${CTR_PROMPT}"
docker cp "${DESC_FILE}" "${CONTAINER_NAME}:${CTR_DESC}"

docker exec -i "${CONTAINER_NAME}" python3 - "${MODEL_ID}" "${CTR_PROMPT}" "${CTR_DESC}" <<'PY'
import json, sqlite3, sys, time

model_id, prompt_path, desc_path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(prompt_path, "r", encoding="utf-8") as f:
    system = f.read()
if system.endswith("\n"):
    system = system[:-1]
with open(desc_path, "r", encoding="utf-8") as f:
    description = f.read().strip()

con = sqlite3.connect("/app/backend/data/webui.db", timeout=30)
con.execute("PRAGMA busy_timeout=30000")
cur = con.cursor()
row = cur.execute("SELECT meta, params FROM model WHERE id=?", (model_id,)).fetchone()
if not row:
    raise SystemExit(f"model not found: {model_id}")

meta = json.loads(row[0]) if isinstance(row[0], str) else (row[0] or {})
params = json.loads(row[1]) if isinstance(row[1], str) else (row[1] or {})
meta = dict(meta or {})
params = dict(params or {})
meta["description"] = description
params["system"] = system
now = int(time.time())
cur.execute(
    "UPDATE model SET meta=?, params=?, updated_at=? WHERE id=?",
    (json.dumps(meta, ensure_ascii=False), json.dumps(params, ensure_ascii=False), now, model_id),
)
con.commit()
saved_meta, saved_params = cur.execute("SELECT meta, params FROM model WHERE id=?", (model_id,)).fetchone()
con.close()
meta_obj = json.loads(saved_meta) if isinstance(saved_meta, str) else saved_meta
params_obj = json.loads(saved_params) if isinstance(saved_params, str) else saved_params
print("OK: updated 9B WebUI meta/system for", model_id)
print("description:", meta_obj.get("description", ""))
print(params_obj.get("system", ""))
PY
