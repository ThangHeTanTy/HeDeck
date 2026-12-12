"""Plugin mẫu: chụp màn hình máy tính, lưu vào thư mục Ảnh\\HeDeck.

Chép file này làm mẫu để viết plugin của bạn (xem agent/plugins.py).
"""

import datetime
import pathlib

NAME = "Chụp màn hình"
ACTIONS = {
    "full": {"label": "Chụp màn hình", "icon": "screenshot"},
    "folder": {"label": "Mở thư mục ảnh", "icon": "folder"},
}

FOLDER = pathlib.Path.home() / "Pictures" / "HeDeck"


def run(action, args):
    FOLDER.mkdir(parents=True, exist_ok=True)
    if action == "folder":
        import os
        os.startfile(FOLDER)
        return "Đã mở thư mục ảnh"
    from PIL import ImageGrab
    name = datetime.datetime.now().strftime("HeDeck %Y-%m-%d %H-%M-%S.png")
    ImageGrab.grab(all_screens=True).save(FOLDER / name)
    return f"Đã lưu {name}"
