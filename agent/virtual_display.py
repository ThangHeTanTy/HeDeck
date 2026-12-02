"""Nút "Màn hình mở rộng" trên cửa sổ agent.

Driver màn hình ảo dùng Parsec Virtual Display Driver (xem parsec_vdd.py):
cài một lần bằng quyền Administrator; sau đó điện thoại chọn "Màn hình mở
rộng" là agent tự cắm thêm màn hình vào Windows, thoát thì rút ra.
"""

import subprocess
import sys

import parsec_vdd


def status():
    """(số màn hình đang có, đã cài driver chưa)."""
    if sys.platform != "win32":
        return 0, False
    count = 0
    try:
        import screen
        import sources
        screen._dpi_aware()
        count = len(sources.monitors())
    except Exception:
        pass
    return count, parsec_vdd.installed()


def install():
    parsec_vdd.install()


def open_settings():
    subprocess.Popen(["cmd", "/c", "start", "", "ms-settings:display"])
