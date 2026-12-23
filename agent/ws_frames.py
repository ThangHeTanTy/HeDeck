"""Nén tin nhắn chữ, để nguyên gói ảnh.

WebSocket mặc định nén mọi tin nhắn. Khung hình màn hình là JPEG, icon là PNG:
đã nén sẵn, nén lần nữa không nhỏ đi mà mất hơn chục mili giây mỗi khung, lại
chặn cả agent trong lúc đó. Chuẩn nén (RFC 7692) cho phép chọn từng tin nhắn
nén hay không, nên điện thoại bản nào cũng đọc được.
"""

from websockets.extensions.permessage_deflate import (
    ServerPerMessageDeflateFactory)
from websockets.frames import Opcode


class TextOnlyDeflate:
    """Bọc bộ nén có sẵn: gói nhị phân đi thẳng, còn lại nén như thường."""

    def __init__(self, inner):
        self.inner = inner
        self.name = inner.name
        self._raw = False      # đang giữa một tin nhị phân bị chia nhỏ

    def decode(self, frame, *, max_size=None):
        return self.inner.decode(frame, max_size=max_size)

    def encode(self, frame):
        if frame.opcode is Opcode.BINARY:
            self._raw = not frame.fin
            return frame
        if frame.opcode is Opcode.CONT and self._raw:
            self._raw = not frame.fin
            return frame
        return self.inner.encode(frame)


class TextOnlyDeflateFactory(ServerPerMessageDeflateFactory):
    def process_request_params(self, params, accepted_extensions):
        params, inner = super().process_request_params(
            params, accepted_extensions)
        return params, TextOnlyDeflate(inner)


def extensions():
    # Cùng thông số với mặc định của thư viện (ít bộ nhớ, đủ nhỏ).
    return [TextOnlyDeflateFactory(
        server_max_window_bits=12, client_max_window_bits=12,
        compress_settings={"memLevel": 5})]
