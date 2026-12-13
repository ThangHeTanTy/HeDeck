"""Hành động của các loại ô mới: macro nhiều bước, mở web, gõ đoạn văn, ghi
macro từ bàn phím máy tính, lưu/mở tệp bố cục.

Phần phân tích (plan_macro, safe_url, combo_name, layout_name...) không cần
Windows để tự kiểm tra chạy được ở mọi nơi; phần gửi phím và móc bàn phím chỉ
chạy trên Windows.
"""

import json
import pathlib
import re
import threading
import time
from urllib.parse import urlsplit

MAX_STEPS = 60
MAX_WAIT_MS = 10_000
MAX_TEXT = 4000
MAX_TOTAL_WAIT_MS = 60_000


# --------------------------------------------------------------- macro ---

def plan_macro(items):
    """Danh sách bước điện thoại gửi → kế hoạch chạy.

    Mỗi bước là chuỗi: tổ hợp phím ("ctrl+c"), "wait:500" (chờ 500 ms) hoặc
    "text:xin chào" (gõ nguyên văn). Trả về [("keys"|"wait"|"text", giá trị)].
    Bước lạ hay quá dài thì ném ValueError, không chạy dở dang."""
    if not isinstance(items, list):
        items = [items]
    plan, total_wait = [], 0
    for raw in items:
        if not isinstance(raw, str) or not raw.strip():
            continue
        s = raw.strip()
        low = s.lower()
        if low.startswith("wait:"):
            try:
                ms = int(float(low[5:]))
            except ValueError:
                raise ValueError(f"Thời gian chờ không hợp lệ: {s}")
            ms = max(0, min(MAX_WAIT_MS, ms))
            total_wait += ms
            plan.append(("wait", ms))
        elif low.startswith("text:"):
            plan.append(("text", raw.split(":", 1)[1][:MAX_TEXT]))
        else:
            plan.append(("keys", s))
        if len(plan) > MAX_STEPS:
            raise ValueError(f"Macro dài quá {MAX_STEPS} bước")
    if total_wait > MAX_TOTAL_WAIT_MS:
        raise ValueError("Tổng thời gian chờ của macro quá 60 giây")
    if not plan:
        raise ValueError("Macro rỗng")
    return plan


def run_macro(items, gap=0.12):
    """Chạy macro (ở luồng phụ: có bước chờ)."""
    import remote_input
    import win_control
    plan = plan_macro(items)
    for kind, value in plan:
        # Phân tích hết trước khi gõ phím đầu tiên: lỗi thì không chạy dở.
        if kind == "keys":
            win_control.parse_hotkey(value)
    for kind, value in plan:
        if kind == "wait":
            time.sleep(value / 1000)
        elif kind == "text":
            remote_input.type_text(value)
            time.sleep(gap)
        else:
            win_control.press_hotkey(value)
            time.sleep(gap)
    return [v for k, v in plan if k == "keys"]


# ------------------------------------------------------- web, đoạn văn ---

def safe_url(url):
    """Chỉ mở http/https (thêm https:// nếu thiếu). Trả về None nếu không
    phải địa chỉ web: ô URL không được thành đường tắt chạy chương trình."""
    s = (url or "").strip()
    if not s or len(s) > 2000 or any(c in s for c in "\r\n\t"):
        return None
    if "://" not in s:
        s = "https://" + s
    parts = urlsplit(s)
    if parts.scheme not in ("http", "https") or not parts.hostname:
        return None
    try:
        parts.port          # "javascript:alert(1)" → cổng lạ → bỏ
    except ValueError:
        return None
    return s


def open_url(url):
    import webbrowser
    s = safe_url(url)
    if s is None:
        raise ValueError("Chỉ mở được địa chỉ web (http/https)")
    webbrowser.open(s, new=2)
    return s


def type_snippet(text, enter=False):
    import remote_input
    text = str(text or "")[:MAX_TEXT]
    if not text:
        raise ValueError("Đoạn văn rỗng")
    for i in range(0, len(text), 400):
        remote_input.type_text(text[i:i + 400])
    if enter:
        remote_input.type_text("\n")


# ---------------------------------------------------------- ghi macro ---

MOD_VK = {0x10: "shift", 0xA0: "shift", 0xA1: "shift",
          0x11: "ctrl", 0xA2: "ctrl", 0xA3: "ctrl",
          0x12: "alt", 0xA4: "alt", 0xA5: "alt",
          0x5B: "win", 0x5C: "win"}
MOD_ORDER = ["ctrl", "alt", "shift", "win"]
NAMED_VK = {0x0D: "enter", 0x1B: "esc", 0x09: "tab", 0x20: "space",
            0x08: "backspace", 0x2E: "delete", 0x2D: "insert", 0x24: "home",
            0x23: "end", 0x21: "pageup", 0x22: "pagedown", 0x26: "up",
            0x28: "down", 0x25: "left", 0x27: "right", 0x2C: "printscreen",
            0x14: "capslock"}
OEM_VK = {0xBA: ";", 0xBB: "=", 0xBC: ",", 0xBD: "-", 0xBE: ".", 0xBF: "/",
          0xC0: "`", 0xDB: "[", 0xDC: "\\", 0xDD: "]", 0xDE: "'"}


def key_name(vk):
    if vk in NAMED_VK:
        return NAMED_VK[vk]
    if 0x70 <= vk <= 0x87:
        return f"f{vk - 0x6F}"
    if 0x30 <= vk <= 0x39 or 0x41 <= vk <= 0x5A:
        return chr(vk).lower()
    if 0x60 <= vk <= 0x69:           # bàn phím số
        return chr(vk - 0x30)
    return OEM_VK.get(vk)


def combo_name(mods, vk):
    """{'ctrl','shift'}, VK_P → 'ctrl+shift+p'. None nếu phím không gõ được
    lại (phím lạ)."""
    name = key_name(vk)
    if name is None:
        return None
    return "+".join([m for m in MOD_ORDER if m in mods] + [name])


def events_to_steps(events, min_wait_ms=350):
    """[(thời điểm ms, tổ hợp)] → các bước macro, chèn "wait:" khi người
    dùng dừng tay lâu hơn min_wait_ms (làm tròn 50 ms)."""
    steps, last = [], None
    for t, combo in events:
        if last is not None:
            gap = t - last
            if gap >= min_wait_ms:
                steps.append(f"wait:{min(MAX_WAIT_MS, round(gap / 50) * 50)}")
        steps.append(combo)
        last = t
        if len(steps) >= MAX_STEPS:
            break
    return steps


def record_macro(seconds=15):
    """Ghi phím gõ trên bàn phím máy tính cho tới khi bấm Esc (hoặc hết giờ).
    Phím HeDeck tự gửi (touchpad, macro) không bị ghi. Trả về các bước."""
    import ctypes
    from ctypes import wintypes

    user32 = ctypes.windll.user32
    kernel32 = ctypes.windll.kernel32
    WH_KEYBOARD_LL, WM_KEYDOWN, WM_SYSKEYDOWN = 13, 0x100, 0x104
    WM_KEYUP, WM_SYSKEYUP = 0x101, 0x105
    LLKHF_INJECTED = 0x10

    class KBD(ctypes.Structure):
        _fields_ = [("vk", wintypes.DWORD), ("scan", wintypes.DWORD),
                    ("flags", wintypes.DWORD), ("time", wintypes.DWORD),
                    ("extra", ctypes.c_size_t)]

    LRESULT = ctypes.c_ssize_t
    HOOKPROC = ctypes.WINFUNCTYPE(LRESULT, ctypes.c_int, wintypes.WPARAM,
                                  wintypes.LPARAM)
    user32.CallNextHookEx.argtypes = [wintypes.HHOOK, ctypes.c_int,
                                      wintypes.WPARAM, wintypes.LPARAM]
    user32.CallNextHookEx.restype = LRESULT
    user32.SetWindowsHookExW.argtypes = [ctypes.c_int, HOOKPROC,
                                         wintypes.HINSTANCE, wintypes.DWORD]
    user32.SetWindowsHookExW.restype = wintypes.HHOOK

    held, events, done = set(), [], threading.Event()
    start = time.monotonic()

    def proc(code, wparam, lparam):
        if code == 0:
            k = ctypes.cast(lparam, ctypes.POINTER(KBD)).contents
            if not k.flags & LLKHF_INJECTED:
                if wparam in (WM_KEYDOWN, WM_SYSKEYDOWN):
                    if k.vk in MOD_VK:
                        held.add(MOD_VK[k.vk])
                    elif k.vk == 0x1B and not held:
                        done.set()
                    else:
                        combo = combo_name(held, k.vk)
                        if combo:
                            events.append(
                                ((time.monotonic() - start) * 1000, combo))
                elif wparam in (WM_KEYUP, WM_SYSKEYUP) and k.vk in MOD_VK:
                    held.discard(MOD_VK[k.vk])
        return user32.CallNextHookEx(None, code, wparam, lparam)

    cb = HOOKPROC(proc)
    hook = user32.SetWindowsHookExW(WH_KEYBOARD_LL, cb,
                                    kernel32.GetModuleHandleW(None), 0)
    if not hook:
        raise RuntimeError("Windows không cho ghi bàn phím")
    msg = wintypes.MSG()
    deadline = start + min(60, max(2, seconds))
    try:
        while not done.is_set() and time.monotonic() < deadline \
                and len(events) < MAX_STEPS:
            # Móc bàn phím chỉ chạy khi luồng có vòng nhận tin nhắn.
            while user32.PeekMessageW(ctypes.byref(msg), None, 0, 0, 1):
                user32.TranslateMessage(ctypes.byref(msg))
                user32.DispatchMessageW(ctypes.byref(msg))
            time.sleep(0.01)
    finally:
        user32.UnhookWindowsHookEx(hook)
    return events_to_steps(events)


# --------------------------------------------------------- tệp bố cục ---

LAYOUT_EXT = ".hedeck"


def layout_folder():
    return pathlib.Path.home() / "Documents" / "HeDeck"


def layout_name(name):
    """Tên tệp an toàn từ tên người dùng gõ (bỏ ký tự cấm của Windows)."""
    s = re.sub(r'[\\/:*?"<>|\x00-\x1f]', "", str(name or "")).strip(" .")
    return (s[:60] or "Bố cục") + LAYOUT_EXT


def save_layout(name, data):
    if not isinstance(data, dict) or not isinstance(data.get("pages"), list):
        raise ValueError("Bố cục không hợp lệ")
    folder = layout_folder()
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / layout_name(name)
    text = json.dumps({"hedeck_layout": 1, **data}, ensure_ascii=False)
    if len(text) > 2_000_000:
        raise ValueError("Bố cục quá lớn")
    path.write_text(text, encoding="utf-8")
    return path.name


def list_layouts():
    folder = layout_folder()
    if not folder.is_dir():
        return []
    out = []
    for p in sorted(folder.glob("*" + LAYOUT_EXT),
                    key=lambda p: p.stat().st_mtime, reverse=True)[:100]:
        out.append({"name": p.stem, "file": p.name,
                    "time": int(p.stat().st_mtime)})
    return out


def load_layout(file):
    folder = layout_folder()
    path = (folder / pathlib.Path(str(file)).name)
    if path.suffix != LAYOUT_EXT or not path.is_file():
        raise LookupError("Không thấy tệp bố cục này")
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or not isinstance(data.get("pages"), list):
        raise ValueError("Tệp bố cục hỏng")
    data.pop("hedeck_layout", None)
    return data
