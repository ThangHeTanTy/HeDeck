"""Plugin mẫu: bật/tắt đèn, công tắc... qua Home Assistant.

Tạo file %USERPROFILE%\\.hedeck\\home_assistant.json:

    {"url": "http://homeassistant.local:8123",
     "token": "<Long-lived access token trong Profile của Home Assistant>",
     "entities": {"den_phong": "light.phong_ngu", "quat": "switch.quat"}}

Mỗi mục trong "entities" thành một hành động bật/tắt trên điện thoại, ô sáng
lên khi thiết bị đang bật.
"""

import json
import pathlib
import urllib.request

NAME = "Home Assistant"
CONFIG = pathlib.Path.home() / ".hedeck" / "home_assistant.json"


def _config():
    try:
        return json.loads(CONFIG.read_text(encoding="utf-8"))
    except Exception:
        return {}


ACTIONS = {key: {"label": key.replace("_", " ").capitalize(), "icon": "lightbulb"}
           for key in _config().get("entities", {})}


def _call(path, body=None):
    cfg = _config()
    req = urllib.request.Request(
        cfg["url"].rstrip("/") + path,
        data=None if body is None else json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {cfg['token']}",
                 "Content-Type": "application/json"},
        method="GET" if body is None else "POST")
    with urllib.request.urlopen(req, timeout=5) as r:
        return json.loads(r.read() or b"null")


def run(action, args):
    entity = _config()["entities"][action]
    domain = entity.split(".")[0]
    _call(f"/api/services/{domain}/toggle", {"entity_id": entity})
    return "Đã bật/tắt " + action.replace("_", " ")


def state(action, args):
    entity = _config()["entities"][action]
    st = _call(f"/api/states/{entity}")
    on = (st or {}).get("state") == "on"
    return {"label": "Bật" if on else "Tắt", "active": on}
