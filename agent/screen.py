"""Chụp màn hình gửi về điện thoại, hiện phía sau touchpad.

Điện thoại xin từng khung một: nhận xong khung này mới xin khung sau. Nhờ vậy
mạng chậm (4G, ra ngoài qua Tailscale) tự giảm số khung, không dồn ứ.

Phóng to: điện thoại gửi kèm mức zoom, agent cắt đúng vùng quanh con trỏ rồi
mới thu nhỏ — vùng phóng to được gửi ở độ phân giải gốc nên vẫn nét, không
phải phóng một ảnh nhỏ lên. Vùng cắt đứng yên, chỉ trượt theo khi con trỏ đi
sát mép (như kính lúp của Windows), để màn hình khỏi rung theo từng nhích chuột.

Con trỏ không vẽ vào ảnh: agent gửi toạ độ và loại con trỏ (mũi tên, chữ I,
bàn tay...), điện thoại tự vẽ — luôn sắc nét, và di chuột trên desktop đứng yên
không phải gửi lại cả ảnh.

Mỗi gói nhị phân gồm 25 byte đầu rồi tới ảnh JPEG (có thể trống):
    "HDS2"                      4 byte
    rộng, cao của ảnh           2 × uint16
    rộng, cao của màn hình      2 × uint16
    toạ độ con trỏ              2 × int16  (pixel màn hình, -1 nếu ẩn)
    vùng cắt x, y, rộng, cao    4 × uint16 (pixel màn hình)
    loại con trỏ                uint8      (xem CURSOR_KINDS)
Màn hình (vùng cắt) không đổi so với khung trước thì không gửi ảnh, chỉ gửi
phần đầu — đứng yên gần như không tốn dữ liệu.

Chỉ gửi phần thay đổi (điện thoại xin kèm "tiles"): ảnh chia ô TILE×TILE, chỉ
các ô khác khung trước được nén và gửi, điện thoại vẽ chồng lên ảnh cũ. Gõ chữ,
mở menu, nhạc chạy... chỉ tốn vài ô thay vì cả màn hình:
    "HDS3" + 21 byte như trên (rộng, cao là cỡ ảnh đầy đủ)
    số mảnh                     uint16
    mỗi mảnh: x, y, rộng, cao   4 × uint16 (pixel ảnh), độ dài JPEG uint32, JPEG

Con trỏ gửi riêng ("cursor"), 60 lần mỗi giây khi nó di chuyển, để chuột trên
điện thoại mượt dù hình chưa kịp đổi:
    "HDC1", x, y (int16, theo nguồn đang xem, -1 nếu ngoài), loại (uint8)
"""

import io
import struct
import zlib

HEADER = struct.Struct(">4sHHHHhhHHHHB")
MAGIC = b"HDS2"
MAGIC_TILES = b"HDS3"
PART = struct.Struct(">HHHHI")
CURSOR = struct.Struct(">4shhB")
MAGIC_CURSOR = b"HDC1"

# Cạnh ô so sánh (pixel ảnh gửi đi). Thay đổi quá nửa số ô thì gửi cả ảnh.
TILE = 128

QUALITY = {
    "low": (640, 45),
    "mid": (960, 60),
    "high": (1280, 72),
    "max": (1920, 82),
}

# Mã loại con trỏ gửi cho điện thoại. 0: đang ẩn (game, video toàn màn hình).
# Con trỏ riêng của từng app không nhận ra được thì coi như mũi tên.
CURSOR_KINDS = {
    32512: 1,   # IDC_ARROW
    32513: 2,   # IDC_IBEAM
    32649: 3,   # IDC_HAND
    32514: 4,   # IDC_WAIT
    32650: 5,   # IDC_APPSTARTING
    32515: 6,   # IDC_CROSS
    32646: 7,   # IDC_SIZEALL
    32644: 8,   # IDC_SIZEWE
    32645: 9,   # IDC_SIZENS
    32642: 10,  # IDC_SIZENWSE
    32643: 11,  # IDC_SIZENESW
    32648: 12,  # IDC_NO
}
ARROW = 1

# Con trỏ tới sát mép vùng phóng to (trong khoảng này) thì vùng trượt theo.
EDGE = 0.18

_dpi_done = False
_cursor_handles = None


def _dpi_aware():
    """Chụp và đặt con trỏ bằng pixel thật thay vì toạ độ Windows thu nhỏ
    theo DPI.

    Cả tiến trình: "system aware" (cửa sổ agent vẫn được Windows co giãn bình
    thường). Riêng luồng đang chụp/điều khiển: "per-monitor", để khi các màn
    hình có tỉ lệ phóng khác nhau (laptop 150%, màn rời hay màn hình ảo 100%)
    thì toạ độ và ảnh của mọi màn hình vẫn khớp nhau. Gọi mỗi lần, vì luồng
    chạy việc nền thay đổi."""
    global _dpi_done
    try:
        import ctypes
    except Exception:
        return
    if not _dpi_done:
        _dpi_done = True
        try:
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except Exception:
            pass
    try:
        # DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = -4 (Windows 10 1703+).
        fn = ctypes.windll.user32.SetThreadDpiAwarenessContext
        fn.restype = ctypes.c_void_p
        fn.argtypes = [ctypes.c_void_p]
        fn(ctypes.c_void_p(-4))
    except Exception:
        pass


def _cursor():
    """(x, y, loại) của con trỏ. Con trỏ hệ thống dùng chung một handle cho
    mọi app, nên so handle là biết đang là mũi tên, chữ I hay bàn tay."""
    global _cursor_handles
    try:
        import win32gui
        if _cursor_handles is None:
            _cursor_handles = {}
            for idc, kind in CURSOR_KINDS.items():
                try:
                    _cursor_handles[win32gui.LoadCursor(0, idc)] = kind
                except Exception:
                    pass
        flags, handle, (x, y) = win32gui.GetCursorInfo()
        if not flags & 1:            # CURSOR_SHOWING
            return x, y, 0
        return x, y, _cursor_handles.get(handle, ARROW)
    except Exception:
        pass
    try:
        import win32api
        x, y = win32api.GetCursorPos()
        return x, y, ARROW
    except Exception:
        return -1, -1, 0


def _crop(sw, sh, zoom, cx, cy, prev):
    """Vùng cần gửi (x, y, rộng, cao) cho mức zoom, bám theo con trỏ."""
    if zoom <= 1.01:
        return (0, 0, sw, sh)
    cw, ch = max(1, round(sw / zoom)), max(1, round(sh / zoom))
    if cx < 0 or cy < 0:
        cx, cy = sw // 2, sh // 2
    if prev and prev[2] == cw and prev[3] == ch:
        x0, y0 = prev[0], prev[1]
        mx, my = cw * EDGE, ch * EDGE
        if cx < x0 + mx:
            x0 = cx - mx
        elif cx > x0 + cw - mx:
            x0 = cx - cw + mx
        if cy < y0 + my:
            y0 = cy - my
        elif cy > y0 + ch - my:
            y0 = cy - ch + my
    else:
        x0, y0 = cx - cw / 2, cy - ch / 2
    x0 = int(min(max(0, x0), sw - cw))
    y0 = int(min(max(0, y0), sh - ch))
    return (x0, y0, cw, ch)


def grab_rect(x, y, w, h):
    """Chụp đúng một vùng của màn hình ảo Windows (pixel thật).

    Nhanh hơn ImageGrab.grab(bbox, all_screens=True): hàm đó chụp toàn bộ
    các màn hình gộp lại rồi mới cắt."""
    from PIL import Image
    try:
        import win32con
        import win32gui
        import win32ui
        hdc = win32gui.GetWindowDC(0)
        src = win32ui.CreateDCFromHandle(hdc)
        mem = src.CreateCompatibleDC()
        bmp = win32ui.CreateBitmap()
        bmp.CreateCompatibleBitmap(src, w, h)
        mem.SelectObject(bmp)
        try:
            mem.BitBlt((0, 0), (w, h), src, (x, y), win32con.SRCCOPY)
            raw = bmp.GetBitmapBits(True)
        finally:
            win32gui.DeleteObject(bmp.GetHandle())
            mem.DeleteDC()
            src.DeleteDC()
            win32gui.ReleaseDC(0, hdc)
        return Image.frombuffer("RGB", (w, h), raw, "raw", "BGRX", 0, 1)
    except Exception:
        from PIL import ImageGrab
        return ImageGrab.grab(bbox=(x, y, x + w, y + h), all_screens=True)


def _primary_rect():
    try:
        import win32api
        return (0, 0, win32api.GetSystemMetrics(0), win32api.GetSystemMetrics(1))
    except Exception:
        return None


def cursor_in(source):
    """(x, y, loại) của con trỏ tính theo nguồn đang xem (None: màn hình
    chính). Dùng cho luồng con trỏ 60 lần/giây."""
    _dpi_aware()
    cx, cy, kind = _cursor()
    if source is None:
        rect = _primary_rect()
    else:
        import sources
        rect = sources.rect_of(*source)
    if rect:
        import sources
        cx, cy, kind = sources.relative_cursor(rect, cx, cy, kind)
    cx, cy = (v if -32768 <= v <= 32767 else -1 for v in (cx, cy))
    return cx, cy, kind


def cursor_packet(cx, cy, kind):
    return CURSOR.pack(MAGIC_CURSOR, cx, cy, kind)


def _tile_crcs(img):
    """Dấu vân tay từng ô TILE×TILE của ảnh (đã thu về cỡ gửi đi)."""
    w, h = img.size
    out = {}
    for ty in range(0, h, TILE):
        for tx in range(0, w, TILE):
            box = (tx, ty, min(w, tx + TILE), min(h, ty + TILE))
            out[(tx, ty)] = zlib.crc32(img.crop(box).tobytes())
    return out


def _merge_rows(changed, w, h):
    """Gộp các ô thay đổi liền nhau trên cùng một hàng thành một mảnh."""
    rects = []
    for ty in sorted({y for _, y in changed}):
        xs = sorted(x for x, y in changed if y == ty)
        start = prev = xs[0]
        for x in xs[1:] + [None]:
            if x is not None and x == prev + TILE:
                prev = x
                continue
            rects.append((start, ty, min(w, prev + TILE) - start,
                          min(h, ty + TILE) - ty))
            if x is not None:
                start = prev = x
    return rects


def capture(level="mid", zoom=1.0, state=None, source=None, tiles=False):
    """Chụp màn hình chính, hoặc nguồn đã chọn cho chế độ màn hình phụ
    (source, xem sources.parse). Trả về (gói nhị phân, trạng thái mới).

    state là trạng thái lần trước cho cùng điện thoại (vân tay, vùng cắt,
    các ô): nội dung không đổi thì gói chỉ có phần đầu (toạ độ và loại con
    trỏ); tiles=True thì chỉ gửi các ô đổi. Toạ độ con trỏ tính theo nguồn.
    """
    from PIL import Image

    state = state or {}
    if state.get("source", source) != source:
        state = {}
    _dpi_aware()
    max_w, quality = QUALITY.get(level, QUALITY["mid"])
    try:
        zoom = min(4.0, max(1.0, float(zoom)))
    except (TypeError, ValueError):
        zoom = 1.0
    cx, cy, kind = _cursor()
    if source is None:
        rect = _primary_rect()
        if rect:
            shot = grab_rect(*rect)
        else:
            from PIL import ImageGrab
            shot = ImageGrab.grab()
    else:
        import sources
        rect = sources.rect_of(*source)
        shot = sources.grab(*source, rect)
        cx, cy, kind = sources.relative_cursor(rect, cx, cy, kind)
    sw, sh = shot.size
    cx, cy = (v if -32768 <= v <= 32767 else -1 for v in (cx, cy))
    crop = _crop(sw, sh, zoom, cx, cy, state.get("crop"))
    x0, y0, cw, ch = crop
    if crop != (0, 0, sw, sh):
        shot = shot.crop((x0, y0, x0 + cw, y0 + ch))

    # Vân tay của cả vùng (CRC32 trên điểm ảnh gốc: nhanh, và không bỏ sót
    # thay đổi nhỏ như một chữ vừa gõ). Không đổi thì khỏi nén, khỏi gửi.
    digest = zlib.crc32(shot.tobytes()) ^ hash(crop)

    def head(magic, fw, fh):
        return HEADER.pack(magic, fw, fh, sw, sh, cx, cy, x0, y0, cw, ch, kind)

    if digest == state.get("digest") and crop == state.get("crop"):
        return head(MAGIC, 0, 0), state

    if cw > max_w:
        shot = shot.resize((max_w, round(ch * max_w / cw)), Image.BILINEAR,
                           reducing_gap=2.0)
    shot = shot.convert("RGB")
    fw, fh = shot.size
    new_state = {"digest": digest, "crop": crop, "source": source,
                 "size": (fw, fh)}

    if tiles:
        crcs = new_state["tiles"] = _tile_crcs(shot)
        old = state.get("tiles")
        if (old and state.get("size") == (fw, fh)
                and state.get("crop") == crop):
            changed = [k for k, v in crcs.items() if old.get(k) != v]
            if not changed:
                return head(MAGIC, 0, 0), new_state
            if len(changed) * 2 <= len(crcs):
                parts = []
                for x, y, w, h in _merge_rows(changed, fw, fh):
                    buf = io.BytesIO()
                    shot.crop((x, y, x + w, y + h)).save(
                        buf, "JPEG", quality=quality)
                    data = buf.getvalue()
                    parts.append(PART.pack(x, y, w, h, len(data)) + data)
                return (head(MAGIC_TILES, fw, fh)
                        + struct.pack(">H", len(parts)) + b"".join(parts),
                        new_state)

    buf = io.BytesIO()
    shot.save(buf, "JPEG", quality=quality)
    return head(MAGIC, fw, fh) + buf.getvalue(), new_state
