"""Windows báo ngay khi cửa sổ đổi, thay vì chờ nhịp 1,5 giây.

Dùng SetWinEventHook (API có tài liệu, chạy ngoài tiến trình khác: không cắm
gì vào game hay ứng dụng, phần mềm chống gian lận không để ý). Agent chỉ dùng
sự kiện để biết "có gì vừa đổi" rồi tự đọc lại trạng thái như cũ — nên lỡ mất
một sự kiện cũng không sao, nhịp đều vẫn chạy phía sau.
"""

import ctypes
import sys
import threading
import time
from ctypes import wintypes

FOREGROUND = 0x0003
MINIMIZE_START, MINIMIZE_END = 0x0016, 0x0017
OBJ_DESTROY, OBJ_HIDE = 0x8001, 0x8003       # ở giữa là OBJ_SHOW 0x8002
RANGES = ((FOREGROUND, FOREGROUND), (MINIMIZE_START, MINIMIZE_END),
          (OBJ_DESTROY, OBJ_HIDE))

# Nút bấm, dòng chữ, tooltip... trong cửa sổ cũng sinh sự kiện hiện/ẩn, có lúc
# hàng trăm cái một giây. Báo thưa thôi: một lần là đủ để agent đọc lại.
MIN_GAP = 0.05


def wanted(event, hwnd, id_object, id_child):
    """Chỉ quan tâm chính cửa sổ, không phải thứ nằm bên trong nó."""
    return bool(hwnd) and id_object == 0 and id_child == 0


def is_urgent(event):
    """Đổi cửa sổ đang dùng thì báo liền; mở/đóng cửa sổ thì gom lại chút."""
    return event in (FOREGROUND, MINIMIZE_START, MINIMIZE_END)


class Throttle:
    """Bỏ bớt sự kiện dồn dập, tính riêng cho loại gấp và không gấp."""

    def __init__(self, gap=MIN_GAP, clock=time.monotonic):
        self.gap, self.clock = gap, clock
        self._last = {}

    def ok(self, urgent):
        now = self.clock()
        if now - self._last.get(urgent, -1e9) < self.gap:
            return False
        self._last[urgent] = now
        return True


def start(on_change, log=print):
    """Nghe sự kiện ở một luồng riêng. on_change(urgent) được gọi từ luồng
    đó. Trả về False nếu máy này không có (không phải Windows)."""
    if sys.platform != "win32":
        return False
    threading.Thread(target=_run, args=(on_change, log),
                     name="hedeck-winevents", daemon=True).start()
    return True


def _run(on_change, log):
    try:
        # Bản nạp riêng: đặt kiểu tham số ở đây không ảnh hưởng nơi khác cũng
        # đang dùng ctypes.windll.user32.
        user32 = ctypes.WinDLL("user32", use_last_error=True)
        proc_t = ctypes.WINFUNCTYPE(
            None, wintypes.HANDLE, wintypes.DWORD, wintypes.HWND,
            wintypes.LONG, wintypes.LONG, wintypes.DWORD, wintypes.DWORD)
        user32.SetWinEventHook.argtypes = (
            wintypes.DWORD, wintypes.DWORD, wintypes.HMODULE, proc_t,
            wintypes.DWORD, wintypes.DWORD, wintypes.DWORD)
        user32.SetWinEventHook.restype = wintypes.HANDLE
        user32.GetMessageW.argtypes = (
            ctypes.POINTER(wintypes.MSG), wintypes.HWND, wintypes.UINT,
            wintypes.UINT)
        user32.GetMessageW.restype = ctypes.c_int
        user32.DispatchMessageW.argtypes = (ctypes.POINTER(wintypes.MSG),)
        user32.GetAncestor.argtypes = (wintypes.HWND, wintypes.UINT)
        user32.GetAncestor.restype = wintypes.HWND
        ga_root = 2
        gate = Throttle()

        def handler(_hook, event, hwnd, id_object, id_child, _thread, _ms):
            try:
                if not wanted(event, hwnd, id_object, id_child):
                    return
                urgent = is_urgent(event)
                if not urgent:
                    # Cửa sổ con hiện/ẩn thì bỏ qua. Vừa huỷ xong thì không
                    # hỏi được cha nữa (trả về 0): coi như cần đọc lại.
                    root = user32.GetAncestor(hwnd, ga_root)
                    if root and root != hwnd:
                        return
                if gate.ok(urgent):
                    on_change(urgent)
            except Exception:
                pass    # lỗi trong lời gọi lại của Windows không được thoát ra

        callback = proc_t(handler)      # giữ tham chiếu suốt vòng lặp
        hooks = [user32.SetWinEventHook(lo, hi, None, callback, 0, 0, 0)
                 for lo, hi in RANGES]
        if not any(hooks):
            log("Không nghe được sự kiện cửa sổ, vẫn chạy theo nhịp 1,5 giây.")
            return
        msg = wintypes.MSG()
        while user32.GetMessageW(ctypes.byref(msg), None, 0, 0) > 0:
            user32.DispatchMessageW(ctypes.byref(msg))
    except Exception as exc:
        log("Không nghe được sự kiện cửa sổ:", exc)
