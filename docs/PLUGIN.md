# Plugin — tự viết thêm hành động cho ô

Một plugin là **một tệp `.py`**. Agent nạp plugin lúc khởi động; trên điện
thoại, tạo ô loại **Plugin** rồi chọn hành động của plugin đó.

## Đặt plugin ở đâu

| Bản agent | Thư mục |
|---|---|
| `HeDeckAgent.exe` | `%USERPROFILE%\.hedeck\plugins` (ví dụ `C:\Users\Ten\.hedeck\plugins`) |
| Chạy từ mã nguồn | `agent\plugins` hoặc thư mục trên |

Tên tệp chỉ gồm chữ thường không dấu, số và `_` (ví dụ `den_phong.py`). Tệp
bắt đầu bằng `_` bị bỏ qua. Chép plugin xong thì mở lại agent.

Agent đi kèm hai plugin mẫu trong `agent/plugins`:

- `chup_man_hinh.py` — chụp màn hình, lưu vào `Ảnh\HeDeck`.
- `home_assistant.py` — bật/tắt đèn, công tắc qua Home Assistant; ô sáng khi
  thiết bị đang bật. Cấu hình trong `%USERPROFILE%\.hedeck\home_assistant.json`
  (xem đầu tệp).

## Viết plugin

```python
NAME = "Đèn phòng"                    # tên hiện trên điện thoại

ACTIONS = {                           # bắt buộc: id -> nhãn và icon
    "bat": {"label": "Bật đèn", "icon": "lightbulb"},
    "tat": {"label": "Tắt đèn", "icon": "lightbulb"},
}


def run(action, args):                # bắt buộc: chạy khi bấm ô
    ...
    return "Đã bật đèn"               # câu báo lại trên điện thoại (tuỳ chọn)


def state(action, args):              # tuỳ chọn: trạng thái hiện trên ô
    return {"label": "21°C", "active": True}
```

- `run` chạy ở luồng phụ, nên có thể gọi mạng hay chờ vài giây mà không làm
  đứng các ô khác. Ném lỗi thì điện thoại hiện "Plugin lỗi: …".
- `state` được hỏi khoảng 5 giây một lần khi ô đang hiện trên màn hình.
  `label` (tối đa 40 ký tự) hiện dưới icon, `active: True` làm ô sáng viền.
- Lỗi khi nạp plugin được ghi vào nhật ký agent (cửa sổ HeDeck → Nhật ký).

## An toàn

Plugin chạy với quyền của agent — giống mọi chương trình bạn tự chạy trên máy.
Chỉ chép plugin từ nguồn bạn tin. Agent chỉ đọc plugin trong hai thư mục trên;
điện thoại chỉ chọn được hành động plugin đã khai báo, không gửi được mã để chạy.
