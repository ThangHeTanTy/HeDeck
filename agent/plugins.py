"""Plugin: tự viết thêm hành động cho ô bằng Python.

Mỗi plugin là một file .py trong thư mục plugins (cạnh agent, hoặc
%USERPROFILE%\\.hedeck\\plugins cho bản .exe). Plugin khai báo:

    NAME = "Chụp màn hình"            # tên hiện trên điện thoại
    ACTIONS = {
        "full": {"label": "Chụp cả màn hình", "icon": "camera"},
    }

    def run(action, args):            # bắt buộc
        ...
        return "Đã lưu ảnh"           # câu báo lại trên điện thoại (tuỳ chọn)

    def state(action, args):          # tuỳ chọn: trạng thái hiện trên ô
        return {"label": "21°C", "active": True}

Plugin chạy với quyền của agent, giống mọi chương trình bạn tự chạy trên máy:
chỉ chép plugin từ nguồn bạn tin. Agent chỉ đọc plugin trong hai thư mục trên,
không bao giờ tải plugin từ mạng hay từ điện thoại.
"""

import importlib.util
import pathlib
import re
import sys
import traceback

ID_RE = re.compile(r"^[a-z0-9_]{1,40}$")


def folders():
    here = pathlib.Path(getattr(sys, "_MEIPASS", pathlib.Path(__file__).parent))
    out = [pathlib.Path(__file__).parent / "plugins",
           pathlib.Path.home() / ".hedeck" / "plugins"]
    if here != pathlib.Path(__file__).parent:
        out.insert(0, here / "plugins")
    seen, uniq = set(), []
    for f in out:
        key = str(f.resolve()) if f.exists() else str(f)
        if key not in seen:
            seen.add(key)
            uniq.append(f)
    return uniq


class Plugins:
    def __init__(self, log=print):
        self.log = log
        self.loaded = {}      # id -> module
        self.errors = {}      # tên file -> lỗi

    def load(self):
        self.loaded.clear()
        self.errors.clear()
        for folder in folders():
            if not folder.is_dir():
                continue
            for path in sorted(folder.glob("*.py")):
                pid = path.stem.lower()
                if pid.startswith("_") or not ID_RE.match(pid) or pid in self.loaded:
                    continue
                try:
                    spec = importlib.util.spec_from_file_location(
                        f"hedeck_plugin_{pid}", path)
                    mod = importlib.util.module_from_spec(spec)
                    spec.loader.exec_module(mod)
                    if not callable(getattr(mod, "run", None)) or \
                            not isinstance(getattr(mod, "ACTIONS", None), dict):
                        raise ValueError("thiếu ACTIONS hoặc hàm run()")
                    self.loaded[pid] = mod
                except Exception as exc:
                    self.errors[path.name] = f"{type(exc).__name__}: {exc}"
                    self.log(f"Plugin {path.name} lỗi: {exc}")
        if self.loaded:
            self.log(f"Đã nạp {len(self.loaded)} plugin: "
                     + ", ".join(self.loaded))
        return self

    def listing(self):
        out = []
        for pid, mod in self.loaded.items():
            actions = []
            for aid, meta in mod.ACTIONS.items():
                meta = meta if isinstance(meta, dict) else {"label": str(meta)}
                actions.append({
                    "id": str(aid),
                    "label": str(meta.get("label", aid))[:60],
                    "icon": str(meta.get("icon", ""))[:40],
                    "has_state": callable(getattr(mod, "state", None)),
                })
            out.append({"id": pid, "name": str(getattr(mod, "NAME", pid))[:60],
                        "actions": actions})
        return {"plugins": out, "errors": self.errors}

    def _get(self, pid, action):
        mod = self.loaded.get(pid)
        if mod is None:
            raise LookupError("Không có plugin này trên máy tính")
        if action not in mod.ACTIONS:
            raise LookupError("Plugin không có hành động này")
        return mod

    def run(self, pid, action, args):
        mod = self._get(pid, action)
        try:
            msg = mod.run(action, args or {})
        except Exception as exc:
            self.log(f"Plugin {pid}.{action} lỗi:\n{traceback.format_exc()}")
            raise RuntimeError(f"Plugin lỗi: {exc}") from exc
        return str(msg)[:200] if msg else ""

    def state(self, pid, action, args):
        mod = self.loaded.get(pid)
        fn = getattr(mod, "state", None) if mod else None
        if not callable(fn):
            return None
        try:
            st = fn(action, args or {})
        except Exception:
            return None
        if not isinstance(st, dict):
            return None
        return {"label": str(st.get("label", ""))[:40],
                "active": bool(st.get("active", False))}
