"""Ô "hệ thống" có trạng thái thật: mic, loa/tai nghe, độ sáng, sáng/tối.

Khác ô macro (bấm phím rồi đoán), các ô này đọc trạng thái thật của Windows
và điện thoại hiện đúng: mic đang tắt thì ô đỏ dù bạn tắt mic bằng chuột trên
máy tính.

- Mic: tắt/bật tiếng micro mặc định (Core Audio, qua pycaw/comtypes).
- Loa/tai nghe: đổi thiết bị phát mặc định. Windows không có API công khai
  cho việc này; dùng IPolicyConfig — cách mọi công cụ đổi loa (SoundSwitch,
  AudioDeviceCmdlets...) đều dùng, có từ Windows 7 tới 11.
- Độ sáng: màn hình rời qua DDC/CI (dxva2, API có tài liệu), màn hình laptop
  qua WMI. Màn hình không hỗ trợ thì bỏ qua.
- Sáng/tối: đổi chủ đề ứng dụng và hệ thống của Windows (registry
  Personalize), báo cho các app đổi theo.

Night Light không có API: Windows lưu nó trong một khối nhị phân không có tài
liệu, sửa sai có thể làm hỏng thiết lập — nên không làm.

Mọi hàm chạy ở luồng phụ có khởi tạo COM (agent lo việc đó).
"""

import subprocess
import sys

E_RENDER, E_CAPTURE = 0, 1
ROLE_CONSOLE, ROLE_MULTIMEDIA, ROLE_COMMS = 0, 1, 2
DEVICE_STATE_ACTIVE = 1
CLSID_ENUMERATOR = "{BCDE0395-E52F-467C-8E3D-C4579291692E}"
CLSID_POLICY = "{870af99c-171d-4f9e-af0d-e63df40c2bc9}"
IID_POLICY = "{f8679f50-850a-41cf-9c72-430f290290c8}"

_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)


def next_device(ids, current):
    """Thiết bị kế tiếp trong vòng [ids] sau [current] (để một ô bấm là đổi
    loa ↔ tai nghe). current không có trong vòng thì lấy cái đầu."""
    ids = [i for i in ids if i]
    if not ids:
        return None
    if current in ids:
        return ids[(ids.index(current) + 1) % len(ids)]
    return ids[0]


def step_brightness(current, delta):
    """Độ sáng mới, làm tròn theo bước, trong 0..100."""
    try:
        cur = int(current)
    except (TypeError, ValueError):
        cur = 50
    step = abs(int(delta)) or 10
    target = cur + (step if delta > 0 else -step)
    target = round(target / step) * step
    return max(0, min(100, target))


# ------------------------------------------------------------- Core Audio ---

def _enumerator():
    import comtypes
    from comtypes import GUID
    try:
        from pycaw.pycaw import IMMDeviceEnumerator
    except ImportError:
        from pycaw.api.mmdeviceapi import IMMDeviceEnumerator
    return comtypes.CoCreateInstance(
        GUID(CLSID_ENUMERATOR), IMMDeviceEnumerator, comtypes.CLSCTX_INPROC_SERVER)


def _endpoint_volume(device):
    from ctypes import POINTER, cast
    from comtypes import CLSCTX_ALL
    from pycaw.pycaw import IAudioEndpointVolume
    iface = device.Activate(IAudioEndpointVolume._iid_, CLSCTX_ALL, None)
    return cast(iface, POINTER(IAudioEndpointVolume))


def _friendly_name(device):
    try:
        from pycaw.pycaw import AudioUtilities
        return AudioUtilities.CreateDevice(device).FriendlyName or ""
    except Exception:
        return ""


def mic_muted():
    """True/False, None nếu không có micro."""
    try:
        dev = _enumerator().GetDefaultAudioEndpoint(E_CAPTURE, ROLE_CONSOLE)
        return bool(_endpoint_volume(dev).GetMute())
    except Exception:
        return None


def set_mic(muted):
    dev = _enumerator().GetDefaultAudioEndpoint(E_CAPTURE, ROLE_CONSOLE)
    _endpoint_volume(dev).SetMute(1 if muted else 0, None)
    return bool(muted)


def toggle_mic():
    cur = mic_muted()
    if cur is None:
        raise RuntimeError("Không thấy micro nào trên máy tính")
    return set_mic(not cur)


def outputs():
    """[(id, tên, mặc định)] các thiết bị phát đang bật."""
    enum = _enumerator()
    try:
        default = enum.GetDefaultAudioEndpoint(E_RENDER, ROLE_MULTIMEDIA).GetId()
    except Exception:
        default = ""
    coll = enum.EnumAudioEndpoints(E_RENDER, DEVICE_STATE_ACTIVE)
    out = []
    for i in range(coll.GetCount()):
        dev = coll.Item(i)
        dev_id = dev.GetId()
        out.append((dev_id, _friendly_name(dev) or dev_id[-12:], dev_id == default))
    return out


def _policy():
    from ctypes import POINTER, c_int, c_longlong, c_void_p, c_wchar_p
    import comtypes
    from comtypes import COMMETHOD, GUID, HRESULT, IUnknown

    class IPolicyConfig(IUnknown):
        _iid_ = GUID(IID_POLICY)
        # Thứ tự phương thức phải đúng như Windows khai báo; chỉ dùng
        # SetDefaultEndpoint, các hàm trước khai cho đúng vị trí.
        _methods_ = [
            COMMETHOD([], HRESULT, "GetMixFormat",
                      (["in"], c_wchar_p), (["in"], POINTER(c_void_p))),
            COMMETHOD([], HRESULT, "GetDeviceFormat",
                      (["in"], c_wchar_p), (["in"], c_int), (["in"], POINTER(c_void_p))),
            COMMETHOD([], HRESULT, "ResetDeviceFormat", (["in"], c_wchar_p)),
            COMMETHOD([], HRESULT, "SetDeviceFormat",
                      (["in"], c_wchar_p), (["in"], c_void_p), (["in"], c_void_p)),
            COMMETHOD([], HRESULT, "GetProcessingPeriod",
                      (["in"], c_wchar_p), (["in"], c_int),
                      (["in"], POINTER(c_longlong)), (["in"], POINTER(c_longlong))),
            COMMETHOD([], HRESULT, "SetProcessingPeriod",
                      (["in"], c_wchar_p), (["in"], POINTER(c_longlong))),
            COMMETHOD([], HRESULT, "GetShareMode",
                      (["in"], c_wchar_p), (["in"], c_void_p)),
            COMMETHOD([], HRESULT, "SetShareMode",
                      (["in"], c_wchar_p), (["in"], c_void_p)),
            COMMETHOD([], HRESULT, "GetPropertyValue",
                      (["in"], c_wchar_p), (["in"], c_void_p), (["in"], c_void_p)),
            COMMETHOD([], HRESULT, "SetPropertyValue",
                      (["in"], c_wchar_p), (["in"], c_void_p), (["in"], c_void_p)),
            COMMETHOD([], HRESULT, "SetDefaultEndpoint",
                      (["in"], c_wchar_p), (["in"], c_int)),
            COMMETHOD([], HRESULT, "SetEndpointVisibility",
                      (["in"], c_wchar_p), (["in"], c_int)),
        ]

    return comtypes.CoCreateInstance(
        GUID(CLSID_POLICY), IPolicyConfig, comtypes.CLSCTX_ALL)


def set_output(dev_id):
    """Đặt thiết bị phát mặc định cho mọi vai trò (nhạc, game, gọi thoại)."""
    known = {d[0] for d in outputs()}
    if dev_id not in known:
        raise ValueError("Thiết bị âm thanh này không còn cắm")
    policy = _policy()
    for role in (ROLE_CONSOLE, ROLE_MULTIMEDIA, ROLE_COMMS):
        policy.SetDefaultEndpoint(dev_id, role)
    return dev_id


def cycle_output(ids=None):
    """Đổi sang thiết bị kế tiếp: trong [ids] nếu có, không thì mọi thiết bị."""
    devs = outputs()
    pool = [i for i in (ids or []) if i in {d[0] for d in devs}] or \
        [d[0] for d in devs]
    current = next((d[0] for d in devs if d[2]), "")
    target = next_device(pool, current)
    if target is None:
        raise RuntimeError("Không có thiết bị phát nào")
    return set_output(target)


# --------------------------------------------------------------- độ sáng ---

def _physical_monitors():
    import ctypes
    from ctypes import wintypes

    class PHYSICAL_MONITOR(ctypes.Structure):
        _fields_ = [("handle", wintypes.HANDLE),
                    ("desc", wintypes.WCHAR * 128)]

    import win32api
    dxva2 = ctypes.windll.dxva2
    found = []
    for hmon, _, _ in win32api.EnumDisplayMonitors():
        n = wintypes.DWORD()
        if not dxva2.GetNumberOfPhysicalMonitorsFromHMONITOR(
                wintypes.HMONITOR(int(hmon)), ctypes.byref(n)) or not n.value:
            continue
        arr = (PHYSICAL_MONITOR * n.value)()
        if dxva2.GetPhysicalMonitorsFromHMONITOR(
                wintypes.HMONITOR(int(hmon)), n, arr):
            found.append((dxva2, n.value, arr))
    return found


def _ddc_brightness(value=None):
    """Đọc (hoặc đặt) độ sáng các màn hình rời hỗ trợ DDC/CI. Trả về % đầu
    tiên đọc được, None nếu không màn nào hỗ trợ."""
    import ctypes
    from ctypes import wintypes
    result = None
    for dxva2, n, arr in _physical_monitors():
        try:
            for pm in arr:
                lo, cur, hi = wintypes.DWORD(), wintypes.DWORD(), wintypes.DWORD()
                if not dxva2.GetMonitorBrightness(
                        pm.handle, ctypes.byref(lo), ctypes.byref(cur),
                        ctypes.byref(hi)):
                    continue
                span = max(1, hi.value - lo.value)
                if value is not None:
                    raw = lo.value + round(span * value / 100)
                    dxva2.SetMonitorBrightness(pm.handle, raw)
                    pct = value
                else:
                    pct = round((cur.value - lo.value) * 100 / span)
                if result is None:
                    result = pct
        finally:
            dxva2.DestroyPhysicalMonitors(n, arr)
    return result


def _wmi(script):
    r = subprocess.run(["powershell", "-NoProfile", "-Command", script],
                       capture_output=True, text=True, timeout=8,
                       creationflags=_NO_WINDOW)
    return r.stdout.strip()


def brightness():
    """Độ sáng hiện tại (%), None nếu không đọc được."""
    try:
        v = _ddc_brightness()
        if v is not None:
            return v
    except Exception:
        pass
    try:
        out = _wmi("(Get-CimInstance -Namespace root/WMI -ClassName "
                   "WmiMonitorBrightness -ErrorAction Stop | "
                   "Select-Object -First 1).CurrentBrightness")
        return int(out) if out.isdigit() else None
    except Exception:
        return None


def set_brightness(value):
    value = max(0, min(100, int(value)))
    done = False
    try:
        done = _ddc_brightness(value) is not None
    except Exception:
        pass
    try:
        _wmi("$m = Get-CimInstance -Namespace root/WMI -ClassName "
             "WmiMonitorBrightnessMethods -ErrorAction Stop; "
             f"Invoke-CimMethod -InputObject $m -MethodName WmiSetBrightness "
             f"-Arguments @{{Brightness={value}; Timeout=0}} | Out-Null")
        done = True
    except Exception:
        pass
    if not done:
        raise RuntimeError("Màn hình không cho chỉnh độ sáng từ máy tính")
    return value


# ----------------------------------------------------------- sáng / tối ---

_THEME_KEY = r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"


def dark_mode():
    """True nếu Windows đang dùng chủ đề tối cho ứng dụng."""
    try:
        import winreg
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, _THEME_KEY) as k:
            return winreg.QueryValueEx(k, "AppsUseLightTheme")[0] == 0
    except Exception:
        return None


def set_dark(dark):
    import ctypes
    import winreg
    with winreg.CreateKey(winreg.HKEY_CURRENT_USER, _THEME_KEY) as k:
        light = 0 if dark else 1
        winreg.SetValueEx(k, "AppsUseLightTheme", 0, winreg.REG_DWORD, light)
        winreg.SetValueEx(k, "SystemUsesLightTheme", 0, winreg.REG_DWORD, light)
    # Báo các cửa sổ đang mở đổi màu ngay (Explorer, thanh tác vụ, app).
    HWND_BROADCAST, WM_SETTINGCHANGE, SMTO_ABORTIFHUNG = 0xFFFF, 0x1A, 0x2
    res = ctypes.c_size_t()
    ctypes.windll.user32.SendMessageTimeoutW(
        HWND_BROADCAST, WM_SETTINGCHANGE, 0, "ImmersiveColorSet",
        SMTO_ABORTIFHUNG, 2000, ctypes.byref(res))
    return bool(dark)


# -------------------------------------------------------------- tổng hợp ---

def state(with_brightness=False):
    """Trạng thái gửi cho điện thoại. Độ sáng đọc chậm (WMI) nên chỉ đọc khi
    được hỏi."""
    if sys.platform != "win32":
        return {}
    out = {"mic_muted": mic_muted(), "dark": dark_mode()}
    try:
        out["outputs"] = [{"id": i, "name": n, "default": d}
                          for i, n, d in outputs()]
    except Exception:
        out["outputs"] = []
    if with_brightness:
        out["brightness"] = brightness()
    return out


def run(action, params):
    """Thực hiện một hành động của ô hệ thống. Trả về câu ngắn để báo lại."""
    params = params or {}
    if action == "mic":
        return "Đã tắt mic" if toggle_mic() else "Đã bật mic"
    if action == "audio_out":
        dev = cycle_output(params.get("devices") or [])
        name = next((n for i, n, _ in outputs() if i == dev), "")
        return f"Đang phát qua {name}" if name else "Đã đổi thiết bị phát"
    if action in ("brightness_up", "brightness_down"):
        delta = 10 if action == "brightness_up" else -10
        v = set_brightness(step_brightness(brightness(), delta))
        return f"Độ sáng {v}%"
    if action == "dark_mode":
        cur = dark_mode()
        return "Đã chuyển chủ đề tối" if set_dark(not cur) else \
            "Đã chuyển chủ đề sáng"
    raise ValueError(f"Hành động hệ thống lạ: {action}")
