"""Kho ảnh riêng của người dùng (icon tự chọn, hình nền trang deck).

Điện thoại giữ bản chính; máy tính giữ một bản để cài lại app, đổi điện thoại
hay iPhone xoá dữ liệu trang thì ảnh vẫn lấy lại được cùng bố cục. Tên ảnh là
mã băm của chính nội dung, nên không ghi đè nhầm và không gửi trùng.
"""

import hashlib
import re

KEY = re.compile(r"^[0-9a-f]{32}$")
MAX_SIZE = 4 * 1024 * 1024
MAX_FILES = 400


def key_of(data):
    return hashlib.sha256(data).hexdigest()[:32]


class Blobs:
    def __init__(self, root):
        self.root = root

    def _path(self, key):
        # Chỉ nhận đúng dạng mã băm: không có đường nào trỏ ra ngoài thư mục.
        return self.root / key if KEY.match(str(key)) else None

    def get(self, key):
        path = self._path(key)
        try:
            return path.read_bytes() if path else None
        except OSError:
            return None

    def has(self, key):
        path = self._path(key)
        return bool(path) and path.exists()

    def put(self, key, data):
        """Lưu một ảnh. Ném ValueError nếu nội dung không khớp hoặc quá lớn."""
        path = self._path(key)
        if path is None or not data:
            raise ValueError("Ảnh không hợp lệ")
        if len(data) > MAX_SIZE:
            raise ValueError("Ảnh quá lớn (tối đa 4 MB)")
        if key_of(data) != key:
            raise ValueError("Ảnh bị hỏng trên đường gửi")
        if path.exists():
            return
        self.root.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(".tmp")
        tmp.write_bytes(data)
        tmp.replace(path)
        self._trim()

    def _trim(self):
        """Quá nhiều ảnh thì bỏ ảnh cũ nhất, thư mục không phình mãi."""
        files = [p for p in self.root.iterdir() if KEY.match(p.name)]
        if len(files) <= MAX_FILES:
            return
        files.sort(key=lambda p: p.stat().st_mtime)
        for p in files[:len(files) - MAX_FILES]:
            try:
                p.unlink()
            except OSError:
                pass
