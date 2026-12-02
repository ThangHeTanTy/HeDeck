"""Màn hình mở rộng thật cho chế độ màn hình phụ, dùng Parsec Virtual Display
Driver (driver màn hình ảo của Parsec, đã ký số, IddCx).

Khác màn hình ảo "cố định": màn hình này chỉ tồn tại khi agent còn giữ nó.
Điện thoại chọn "Màn hình mở rộng" → agent cắm thêm một màn hình vào Windows
(có trong Settings → Display, kéo chuột và cửa sổ sang được). Điện thoại
thoát → agent rút ra, cửa sổ tự về màn hình chính. Agent tắt hay treo thì
driver tự rút sau khoảng một giây, không để lại màn hình "ma".

Cách điều khiển driver theo dự án mã nguồn mở nomi-san/parsec-vdd
(core/parsec-vdd.h): mở thiết bị theo GUID giao diện, gửi IOCTL thêm/bớt màn
hình, và "ping" (UPDATE) dưới 100 ms một lần để màn hình còn sống.

Cài driver cần quyền Administrator (một lần): install() mở PowerShell bằng
quyền Admin, tải bộ cài từ máy chủ của Parsec, kiểm tra chữ ký số rồi cài im
lặng, kèm vài độ phân giải hợp với điện thoại.
"""

import base64
import os
import re
import subprocess
import sys
import tempfile
import threading
import time
import uuid

ADAPTER_GUID = "00b41627-04c4-429e-a26e-0265cf50c8fa"
DISPLAY_ID = "PSCCDD0"           # tên màn hình trong cây thiết bị của Windows

IOCTL_ADD = 0x0022E004
IOCTL_REMOVE = 0x0022A008
IOCTL_UPDATE = 0x0022A00C
IOCTL_VERSION = 0x0022E010

# Bản "Stable" theo nomi-san/parsec-vdd (Windows 10 19H2 trở lên).
INSTALLER = "parsec-vdd-0.41.0.0.exe"
INSTALLER_URL = "https://builds.parsec.app/vdd/" + INSTALLER

# Độ phân giải thêm cho driver (tối đa 5), hợp với màn hình điện thoại nằm
# ngang (19.5:9, 20:9). Windows vẫn có sẵn các độ phân giải chuẩn 16:9.
PHONE_MODES = [(1600, 720), (1920, 864), (2400, 1080), (2340, 1080),
               (1560, 720)]

PING_EVERY = 0.07                # giây; driver rút màn hình nếu ~1 s không ping


class VddError(Exception):
    pass


# ---------------------------------------------------------------- tiện ích ---

def pick_mode(modes, phone_w, phone_h):
    """Chọn độ phân giải cho màn hình mở rộng từ danh sách (rộng, cao).

    Ưu tiên đúng tỉ lệ màn hình điện thoại (khỏi viền đen), rồi tới cỡ vừa
    đọc: chiều cao khoảng 810 điểm ảnh — đủ chữ to trên màn 6 inch mà vẫn rộng
    chỗ (điện thoại 2400×1080 → khoảng 1800×810)."""
    if not modes:
        return None
    w, h = max(phone_w, phone_h), min(phone_w, phone_h)
    if w <= 0 or h <= 0:
        w, h = 2400, 1080
    aspect = w / h
    target_h = min(h, 810)

    def score(m):
        mw, mh = m
        return (abs(mw / mh - aspect) * 4 + abs(mh - target_h) / target_h
                + (1 if mw > w or mh > h else 0))
    return min(modes, key=score)


def display_index(interface_path):
    """Số thứ tự màn hình Parsec từ đường dẫn giao diện của nó: driver đặt
    "UID" = 256 + số thứ tự mà lệnh ADD trả về. None nếu không phải Parsec."""
    p = (interface_path or "").upper()
    if DISPLAY_ID not in p:
        return None
    m = re.search(r"UID(\d+)", p)
    if not m:
        return None
    return int(m.group(1)) - 0x100


# ----------------------------------------------------------- Windows ctypes ---

def _api():
    import ctypes
    from ctypes import wintypes

    class GUID(ctypes.Structure):
        _fields_ = [("Data1", wintypes.DWORD), ("Data2", wintypes.WORD),
                    ("Data3", wintypes.WORD), ("Data4", ctypes.c_ubyte * 8)]

    class SP_DEVICE_INTERFACE_DATA(ctypes.Structure):
        _fields_ = [("cbSize", wintypes.DWORD), ("InterfaceClassGuid", GUID),
                    ("Flags", wintypes.DWORD),
                    ("Reserved", ctypes.c_size_t)]

    class OVERLAPPED(ctypes.Structure):
        _fields_ = [("Internal", ctypes.c_size_t),
                    ("InternalHigh", ctypes.c_size_t),
                    ("Offset", wintypes.DWORD), ("OffsetHigh", wintypes.DWORD),
                    ("hEvent", wintypes.HANDLE)]

    setupapi = ctypes.WinDLL("setupapi", use_last_error=True)
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)

    setupapi.SetupDiGetClassDevsW.restype = wintypes.HANDLE
    setupapi.SetupDiGetClassDevsW.argtypes = [
        ctypes.POINTER(GUID), wintypes.LPCWSTR, wintypes.HWND, wintypes.DWORD]
    setupapi.SetupDiEnumDeviceInterfaces.argtypes = [
        wintypes.HANDLE, ctypes.c_void_p, ctypes.POINTER(GUID), wintypes.DWORD,
        ctypes.POINTER(SP_DEVICE_INTERFACE_DATA)]
    setupapi.SetupDiGetDeviceInterfaceDetailW.argtypes = [
        wintypes.HANDLE, ctypes.POINTER(SP_DEVICE_INTERFACE_DATA),
        ctypes.c_void_p, wintypes.DWORD, ctypes.POINTER(wintypes.DWORD),
        ctypes.c_void_p]
    setupapi.SetupDiDestroyDeviceInfoList.argtypes = [wintypes.HANDLE]

    kernel32.CreateFileW.restype = wintypes.HANDLE
    kernel32.CreateFileW.argtypes = [
        wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p,
        wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
    kernel32.CreateEventW.restype = wintypes.HANDLE
    kernel32.CreateEventW.argtypes = [ctypes.c_void_p, wintypes.BOOL,
                                      wintypes.BOOL, wintypes.LPCWSTR]
    kernel32.DeviceIoControl.argtypes = [
        wintypes.HANDLE, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD,
        ctypes.c_void_p, wintypes.DWORD, ctypes.POINTER(wintypes.DWORD),
        ctypes.POINTER(OVERLAPPED)]
    kernel32.GetOverlappedResultEx.argtypes = [
        wintypes.HANDLE, ctypes.POINTER(OVERLAPPED),
        ctypes.POINTER(wintypes.DWORD), wintypes.DWORD, wintypes.BOOL]
    kernel32.CloseHandle.argtypes = [wintypes.HANDLE]

    def guid(text):
        u = uuid.UUID(text)
        g = GUID()
        g.Data1, g.Data2, g.Data3 = u.time_low, u.time_mid, u.time_hi_version
        for i, b in enumerate(u.bytes[8:]):
            g.Data4[i] = b
        return g

    return ctypes, wintypes, setupapi, kernel32, guid, SP_DEVICE_INTERFACE_DATA, OVERLAPPED


# INVALID_HANDLE_VALUE (-1) như HANDLE trả về qua ctypes: số không dấu.
INVALID_HANDLE = __import__("ctypes").c_void_p(-1).value


def device_path():
    """Đường dẫn thiết bị của driver, hoặc None nếu chưa cài / đang tắt."""
    if sys.platform != "win32":
        return None
    ctypes, wintypes, setupapi, _, guid, IFD, _ = _api()
    g = guid(ADAPTER_GUID)
    DIGCF_PRESENT, DIGCF_DEVICEINTERFACE = 0x2, 0x10
    hdev = setupapi.SetupDiGetClassDevsW(ctypes.byref(g), None, None,
                                         DIGCF_PRESENT | DIGCF_DEVICEINTERFACE)
    if not hdev or hdev == INVALID_HANDLE:
        return None
    try:
        ifd = IFD()
        ifd.cbSize = ctypes.sizeof(IFD)
        if not setupapi.SetupDiEnumDeviceInterfaces(
                hdev, None, ctypes.byref(g), 0, ctypes.byref(ifd)):
            return None
        need = wintypes.DWORD(0)
        setupapi.SetupDiGetDeviceInterfaceDetailW(
            hdev, ctypes.byref(ifd), None, 0, ctypes.byref(need), None)
        if not need.value:
            return None
        buf = ctypes.create_string_buffer(need.value)
        # cbSize của SP_DEVICE_INTERFACE_DETAIL_DATA_W: 8 (64 bit) / 6 (32 bit)
        ctypes.c_uint32.from_buffer(buf).value = (
            8 if ctypes.sizeof(ctypes.c_void_p) == 8 else 6)
        if not setupapi.SetupDiGetDeviceInterfaceDetailW(
                hdev, ctypes.byref(ifd), buf, need, None, None):
            return None
        return ctypes.wstring_at(ctypes.addressof(buf) + 4)
    finally:
        setupapi.SetupDiDestroyDeviceInfoList(hdev)


def installed():
    try:
        return device_path() is not None
    except Exception:
        return False


class Vdd:
    """Giữ kết nối tới driver và các màn hình đã cắm. Dùng chung một bản."""

    def __init__(self):
        self._lock = threading.Lock()
        self._handle = None
        self._displays = []
        self._thread = None

    # -- IOCTL ----------------------------------------------------------

    def _open(self):
        if self._handle:
            return
        path = device_path()
        if path is None:
            raise VddError("missing")
        ctypes, _, _, kernel32, _, _, _ = _api()
        GENERIC_RW = 0x80000000 | 0x40000000
        SHARE_RW = 0x1 | 0x2
        FLAGS = 0x80 | 0x20000000 | 0x40000000 | 0x80000000
        h = kernel32.CreateFileW(path, GENERIC_RW, SHARE_RW, None, 3, FLAGS,
                                 None)
        if not h or h == INVALID_HANDLE:
            err = ctypes.get_last_error()
            if err == 5:
                raise VddError("Windows không cho agent điều khiển màn hình "
                               "ảo — chạy HeDeck Agent bằng quyền Administrator")
            raise VddError(f"Không mở được driver màn hình ảo (mã {err})")
        self._handle = h

    def _ioctl(self, code, data=b""):
        ctypes, wintypes, _, kernel32, _, _, OVERLAPPED = _api()
        inbuf = (ctypes.c_ubyte * 32)()
        for i, b in enumerate(data[:32]):
            inbuf[i] = b
        out = wintypes.DWORD(0)
        ov = OVERLAPPED()
        ov.hEvent = kernel32.CreateEventW(None, True, False, None)
        try:
            done = wintypes.DWORD(0)
            ok = kernel32.DeviceIoControl(
                self._handle, code, ctypes.byref(inbuf), 32,
                ctypes.byref(out), ctypes.sizeof(out), None, ctypes.byref(ov))
            if not ok and ctypes.get_last_error() != 997:   # IO_PENDING
                raise VddError(f"Driver từ chối lệnh (mã {ctypes.get_last_error()})")
            if not kernel32.GetOverlappedResultEx(
                    self._handle, ctypes.byref(ov), ctypes.byref(done), 5000,
                    False):
                raise VddError("Driver màn hình ảo không trả lời")
            return out.value
        finally:
            kernel32.CloseHandle(ov.hEvent)

    def _ping_loop(self):
        while True:
            with self._lock:
                if not self._displays or not self._handle:
                    self._thread = None
                    return
                try:
                    self._ioctl(IOCTL_UPDATE)
                except Exception:
                    pass
            time.sleep(PING_EVERY)

    # -- dùng ngoài -----------------------------------------------------

    @property
    def displays(self):
        return list(self._displays)

    def add(self):
        """Cắm thêm một màn hình. Trả về số thứ tự của nó."""
        with self._lock:
            self._open()
            idx = self._ioctl(IOCTL_ADD)
            self._ioctl(IOCTL_UPDATE)
            if idx >= 0xFFFF:
                raise VddError("Driver không thêm được màn hình")
            self._displays.append(idx)
            if self._thread is None:
                self._thread = threading.Thread(
                    target=self._ping_loop, daemon=True, name="hedeck-vdd")
                self._thread.start()
            return idx

    def remove(self, idx):
        with self._lock:
            if idx not in self._displays or not self._handle:
                return
            data = bytes([(idx >> 8) & 0xFF, idx & 0xFF])  # 16 bit, big-endian
            try:
                self._ioctl(IOCTL_REMOVE, data)
                self._ioctl(IOCTL_UPDATE)
            finally:
                self._displays.remove(idx)

    def remove_all(self):
        for idx in self.displays:
            try:
                self.remove(idx)
            except Exception:
                pass


# ------------------------------------------------- màn hình trong Windows ---

def find_monitor(idx):
    """Tên thiết bị GDI (\\\\.\\DISPLAYn) của màn hình Parsec số idx, nếu Windows
    đã bật nó lên màn hình nền."""
    import win32api
    i = 0
    while True:
        try:
            adapter = win32api.EnumDisplayDevices(None, i)
        except Exception:
            return None
        i += 1
        j = 0
        while True:
            try:
                mon = win32api.EnumDisplayDevices(adapter.DeviceName, j, 1)
            except Exception:
                break
            j += 1
            if display_index(mon.DeviceID) == idx and adapter.StateFlags & 1:
                return adapter.DeviceName


def set_mode(device, phone_w, phone_h):
    """Đặt độ phân giải của màn hình mới cho hợp với điện thoại. Trả về
    (rộng, cao) đã đặt, hoặc None."""
    import win32api
    import win32con
    modes, i = set(), 0
    while True:
        try:
            dm = win32api.EnumDisplaySettings(device, i)
        except Exception:
            break
        i += 1
        if dm.PelsWidth >= dm.PelsHeight:           # chỉ màn hình ngang
            modes.add((dm.PelsWidth, dm.PelsHeight))
    best = pick_mode(sorted(modes), phone_w, phone_h)
    if not best:
        return None
    dm = win32api.EnumDisplaySettings(device, win32con.ENUM_CURRENT_SETTINGS)
    if (dm.PelsWidth, dm.PelsHeight) == best:
        return best
    dm.PelsWidth, dm.PelsHeight = best
    dm.Fields = win32con.DM_PELSWIDTH | win32con.DM_PELSHEIGHT
    win32api.ChangeDisplaySettingsEx(device, dm, win32con.CDS_UPDATEREGISTRY)
    return best


# --------------------------------------------------------------- cài đặt ---

def install_script():
    """Lệnh PowerShell (chạy bằng quyền Admin) tải, kiểm chữ ký, cài driver
    và thêm độ phân giải cho điện thoại."""
    modes = "; ".join(
        f"Set-Mode {i} {w} {h}" for i, (w, h) in enumerate(PHONE_MODES))
    return f"""
$ErrorActionPreference = 'Stop'
$Host.UI.RawUI.WindowTitle = 'HeDeck - Cai man hinh mo rong'
function Set-Mode($i, $w, $h) {{
  $k = "HKLM:\\SOFTWARE\\Parsec\\vdd\\$i"
  New-Item -Path $k -Force | Out-Null
  New-ItemProperty -Path $k -Name width -PropertyType DWord -Value $w -Force | Out-Null
  New-ItemProperty -Path $k -Name height -PropertyType DWord -Value $h -Force | Out-Null
  New-ItemProperty -Path $k -Name hz -PropertyType DWord -Value 60 -Force | Out-Null
}}
try {{
  Write-Host 'Dang tai driver man hinh ao cua Parsec...'
  [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
  $f = Join-Path $env:TEMP '{INSTALLER}'
  Invoke-WebRequest -UseBasicParsing '{INSTALLER_URL}' -OutFile $f
  $sig = Get-AuthenticodeSignature $f
  Write-Host ('Chu ky so: ' + $sig.Status + ' - ' + $sig.SignerCertificate.Subject)
  if ($sig.Status -ne 'Valid') {{ throw 'Tep cai khong co chu ky so hop le, da dung lai.' }}
  {modes}
  Write-Host 'Dang cai (vai giay)...'
  Start-Process $f -ArgumentList '/S' -Wait
  Remove-Item $f -ErrorAction SilentlyContinue
  Write-Host ''
  Write-Host '[OK] Da cai. Tren dien thoai: Man hinh phu -> Man hinh mo rong.'
  Start-Sleep -Seconds 4
}} catch {{
  Write-Host ''
  Write-Host ('[X] ' + $_.Exception.Message) -ForegroundColor Red
  Write-Host 'Chup man hinh nay de nho ho tro. Nhan Enter de dong.'
  Read-Host | Out-Null
}}
"""


def install():
    """Mở PowerShell bằng quyền Admin để cài driver. Windows hỏi (UAC)."""
    if sys.platform != "win32":
        raise VddError("Chỉ cài được trên Windows")
    path = os.path.join(tempfile.gettempdir(), "hedeck_cai_man_hinh.ps1")
    # BOM để PowerShell 5 đọc đúng UTF-8.
    with open(path, "w", encoding="utf-8-sig") as f:
        f.write(install_script())
    inner = (f"-NoProfile -ExecutionPolicy Bypass -File \"{path}\"")
    outer = ("Start-Process powershell -Verb RunAs -ArgumentList "
             + "'" + inner.replace("'", "''") + "'")
    encoded = base64.b64encode(outer.encode("utf-16-le")).decode()
    subprocess.Popen(["powershell", "-NoProfile", "-WindowStyle", "Hidden",
                      "-EncodedCommand", encoded],
                     creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
