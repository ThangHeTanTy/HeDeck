"""Bài đang phát trên máy tính: tên bài, ca sĩ, app, đang phát hay tạm dừng,
và âm lượng chung.

Windows gom mọi trình phát (Spotify, YouTube trong Chrome/Edge, Media
Player...) vào một chỗ — bảng nhạc hiện khi bấm phím âm lượng. Đọc qua
GlobalSystemMediaTransportControlsSessionManager (thư viện pywinrt). Thiếu thư
viện hay Windows không trả lời thì trả None, điện thoại chỉ hiện nút điều
khiển như trước.
"""

import re

PLAYING = 4

# Tên dễ đọc cho các app hay gặp (theo "AppUserModelID" Windows báo về).
KNOWN_APPS = {
    "spotify": "Spotify",
    "308046b0af4a39cb": "Firefox",      # AppUserModelID của Firefox
    "chrome": "Chrome",
    "msedge": "Edge",
    "firefox": "Firefox",
    "opera": "Opera",
    "brave": "Brave",
    "zunemusic": "Media Player",
    "zunevideo": "Phim & TV",
    "vlc": "VLC",
    "foobar2000": "foobar2000",
    "aimp": "AIMP",
    "itunes": "iTunes",
    "applemusic": "Apple Music",
    "tidal": "TIDAL",
    "deezer": "Deezer",
    "zingmp3": "Zing MP3",
    "nhaccuatui": "NhacCuaTui",
}


def app_name(aumid):
    """'Spotify.exe' → 'Spotify'; 'Microsoft.ZuneMusic_8wekyb3d8bbwe!...' →
    'Media Player'; 'Chrome' → 'Chrome'."""
    raw = (aumid or "").strip()
    if not raw:
        return ""
    key = re.sub(r"[^a-z0-9]", "", raw.lower())
    for k, name in KNOWN_APPS.items():
        if k in key:
            return name
    base = raw.split("!")[-1].split("\\")[-1]
    base = re.sub(r"\.exe$", "", base, flags=re.I)
    base = base.split("_")[0].split(".")[-1]
    return base[:24]


def init_thread():
    """Khởi tạo COM kiểu đa luồng (MTA) cho luồng riêng đọc nhạc: API phát
    nhạc của Windows chờ kết quả (.get()) an toàn ở MTA, còn luồng STA có thể
    treo. Agent chạy read() trên một luồng riêng có khởi tạo này."""
    try:
        import pythoncom
        pythoncom.CoInitializeEx(0)          # COINIT_MULTITHREADED
    except Exception:
        pass


def _master_volume():
    """(âm lượng 0..100, tắt tiếng) của loa mặc định, hoặc (None, None)."""
    try:
        from pycaw.pycaw import AudioUtilities
        dev = AudioUtilities.GetSpeakers()
        ev = getattr(dev, "EndpointVolume", None)
        if ev is None:
            from ctypes import POINTER, cast
            from comtypes import CLSCTX_ALL
            from pycaw.pycaw import IAudioEndpointVolume
            iface = dev.Activate(IAudioEndpointVolume._iid_, CLSCTX_ALL, None)
            ev = cast(iface, POINTER(IAudioEndpointVolume))
        return (round(ev.GetMasterVolumeLevelScalar() * 100),
                bool(ev.GetMute()))
    except Exception:
        return None, None


_manager = None
_art_cache = {}     # (tên bài, ca sĩ) -> ảnh bìa base64 (hoặc "")


def _thumbnail(props):
    """Ảnh bìa bài hát thu nhỏ 160 px, JPEG base64. Rỗng nếu không có."""
    key = (getattr(props, "title", ""), getattr(props, "artist", ""))
    if key in _art_cache:
        return _art_cache[key]
    art = ""
    try:
        ref = props.thumbnail
        if ref is not None:
            import base64
            import io

            from PIL import Image
            from winrt.windows.storage.streams import Buffer, InputStreamOptions
            stream = ref.open_read_async().get()
            size = min(int(stream.size), 4 * 1024 * 1024)
            buf = Buffer(size)
            stream.read_async(buf, size, InputStreamOptions.READ_AHEAD).get()
            raw = bytes(buf)[:buf.length]
            img = Image.open(io.BytesIO(raw)).convert("RGB")
            img.thumbnail((160, 160))
            out = io.BytesIO()
            img.save(out, "JPEG", quality=80)
            art = base64.b64encode(out.getvalue()).decode()
    except Exception:
        art = ""
    if len(_art_cache) > 50:
        _art_cache.clear()
    _art_cache[key] = art
    return art


def read():
    """Trạng thái hiện tại (dict), {} nếu không có gì đang phát, None nếu
    máy không đọc được (thiếu thư viện). Chạy ở luồng phụ: hàm chờ Windows."""
    global _manager
    try:
        from winrt.windows.media.control import (
            GlobalSystemMediaTransportControlsSessionManager as Manager)
    except Exception:
        return None
    volume, muted = _master_volume()
    out = {"volume": volume, "muted": muted}
    try:
        if _manager is None:
            _manager = Manager.request_async().get()
        session = _manager.get_current_session()
    except Exception:
        _manager = None
        return out
    if session is None:
        return out
    try:
        props = session.try_get_media_properties_async().get()
        info = session.get_playback_info()
    except Exception:
        return out
    out.update({
        "title": (getattr(props, "title", "") or "")[:120] if props else "",
        "artist": (getattr(props, "artist", "") or "")[:120] if props else "",
        "album": (getattr(props, "album_title", "") or "")[:120] if props else "",
        "app": app_name(getattr(session, "source_app_user_model_id", "")),
        "playing": bool(info) and int(info.playback_status) == PLAYING,
        "art": _thumbnail(props) if props else "",
    })
    return out
