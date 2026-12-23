<div align="center">

<img src="docs/images/logo-small.png" width="120" alt="HeDeck">

# HeDeck

**Biến điện thoại Android thành bàn điều khiển cho thiết bị Windows.**

Chạm một ô là ứng dụng trên máy tính mở lên và nhảy ra trước. Kèm điều khiển
nhạc, âm lượng riêng từng ứng dụng, và các ô macro gõ tổ hợp phím.

**🇻🇳 Tiếng Việt** · [🇬🇧 English](README.en.md)

<a href="https://thanghetanty.github.io/HeDeck/"><img src="https://img.shields.io/badge/T%E1%BA%A3i%20v%E1%BB%81-Trang%20t%E1%BA%A3i%20HeDeck-7B6EF6?style=for-the-badge" alt="Trang tải HeDeck"></a>
<a href="https://github.com/ThangHeTanTy/HeDeck/releases/latest/download/HeDeckAgent.zip"><img src="https://img.shields.io/badge/Windows%2010%2F11-HeDeckAgent.zip-0078D4?style=for-the-badge" alt="Tải cho Windows"></a>
<a href="https://github.com/ThangHeTanTy/HeDeck/releases/latest/download/HeDeck.apk"><img src="https://img.shields.io/badge/Android%207%2B-HeDeck.apk-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Tải cho Android"></a>

<a href="https://github.com/ThangHeTanTy/HeDeck/releases/latest"><img src="https://img.shields.io/github/v/release/ThangHeTanTy/HeDeck?label=phi%C3%AAn%20b%E1%BA%A3n&color=7B6EF6" alt="Phiên bản mới nhất"></a>
<a href="https://github.com/ThangHeTanTy/HeDeck/releases"><img src="https://img.shields.io/github/downloads/ThangHeTanTy/HeDeck/total?label=l%C6%B0%E1%BB%A3t%20t%E1%BA%A3i&color=3FB27F" alt="Lượt tải"></a>
<a href="https://github.com/ThangHeTanTy/HeDeck/stargazers"><img src="https://img.shields.io/github/stars/ThangHeTanTy/HeDeck?style=flat&label=sao&color=E0A030" alt="Sao trên GitHub"></a>

<img src="docs/images/deck-5x2.png" width="620" alt="Giao diện HeDeck">

</div>

---

## Nó làm được gì

| | |
|---|---|
| **Mở và chuyển ứng dụng** | Chạm ô là app mở lên rồi nhảy ra trước. Đang chạy thì chạm để thu nhỏ, giữ 3 giây để tắt hẳn. |
| **Chọn từng cửa sổ** | Mở 3 cửa sổ Chrome thì ô hiện số 1, 2, 3 phía trên icon — chạm số nào ra cửa sổ đó, như taskbar Windows. |
| **Tự đổi trang** | Như Stream Deck: vào Liên Minh thì deck tự sang trang Game, về desktop thì về trang Làm việc. |
| **Touchpad và bàn phím** | Điều khiển chuột, cuộn, kéo thả và gõ chữ tiếng Việt từ xa. |
| **Màn hình phụ** | Điện thoại hiện một cửa sổ (Discord, OBS, Spotify…) hoặc một màn hình của máy tính, chạm thẳng lên hình để điều khiển. Cài thêm màn hình ảo thì thành màn hình mở rộng thật: kéo cửa sổ sang. Xem [MAN_HINH_PHU.md](docs/MAN_HINH_PHU.md). |
| **Giao diện** | Bảy chủ đề (có nền đen tuyền cho màn OLED), tự chọn màu nhấn, hình nền riêng cho từng trang, dùng ảnh hoặc GIF của bạn làm icon. |
| **Dùng từ xa qua Internet** | Ở ngoài vẫn điều khiển được máy ở nhà qua Tailscale (mã hoá, không mở cổng router), xem màn hình máy tính ngay trong touchpad, và bật máy đang tắt nhờ điện thoại deck ở nhà làm trạm. Xem [TU_XA.md](docs/TU_XA.md). |
| **iPhone, iPad, trình duyệt** | Agent phục vụ sẵn bản web: quét mã QR trên cửa sổ agent là dùng được trên iPhone/iPad, không cần cài, không cần tài khoản Apple. Xem [CAI_DAT.md](docs/CAI_DAT.md#iphone-ipad--bản-web). |
| **Tiếng Việt / English** | Đổi ngôn ngữ trong bánh răng (hoặc nút 🌐 ở màn hình ghép cặp). Lần đầu tự theo ngôn ngữ của điện thoại. |
| **Đo hiệu năng** | FPS, 1% low, nhiệt độ và tải CPU/GPU, VRAM, RAM, mạng — vòng đo, biểu đồ 60 giây, gọn trong một màn hình ngang. |
| **Màn hình chờ** | Đặt điện thoại nằm ngang thành đồng hồ toàn màn hình (như StandBy của iPhone): số lớn, kim + lịch, chữ đỏ ban đêm, hoặc đồng hồ kèm nhiệt độ máy và **bài đang phát** trên PC. Tự vào khi không chạm lúc đang sạc. |
| **Ô trạng thái thật** | Mic, đổi loa ↔ tai nghe, độ sáng màn hình, chủ đề sáng/tối của Windows — ô hiện đúng trạng thái đang có trên máy, kể cả khi bạn đổi bằng chuột. |
| **OBS** | Đổi cảnh, bật/tắt phát và ghi (kèm đồng hồ LIVE trên ô), tắt tiếng nguồn, ẩn/hiện nguồn qua OBS WebSocket v5. |
| **Thư mục, ô rộng** | Gom cả trang ô vào một ô thư mục. Ô rộng 2×1 cho nhạc (có ảnh bìa), đồng hồ, nhiệt độ CPU/GPU. |
| **Web, đoạn văn, hẹn giờ** | Ô mở trang web, ô gõ sẵn một đoạn văn (email, câu trả lời mẫu), ô hẹn giờ và Pomodoro chạy ngay trên điện thoại. |
| **Bố cục mẫu** | Lần đầu chọn Streamer, Game thủ, Văn phòng hoặc Dựng video là có ngay một trang dùng được. |
| **Sửa bố cục bằng chuột** | Cửa sổ HeDeck → **Sửa bố cục**: kéo thả trên máy tính, lưu là điện thoại nhận ngay. Xuất/nhập tệp `.hedeck` để chia sẻ. |
| **Plugin** | Tự viết hành động bằng Python (đèn Home Assistant, chụp màn hình…). Xem [PLUGIN.md](docs/PLUGIN.md). |
| **Nhiều máy tính** | Một điện thoại điều khiển nhiều PC, mỗi máy một bố cục riêng, đổi máy trong menu. |
| **Ô chế độ** | Một chạm mở và đóng nhiều app: "Chơi game" mở Discord + Liên Minh, tắt Chrome. |
| **Macro phím tắt** | Một ô gõ `ctrl+shift+p`, hoặc cả chuỗi nhiều bước. |
| **Âm lượng riêng từng app** | Hạ nhạc nền mà không hạ giọng nói — thứ mà nút âm lượng trên bàn phím không làm được. |
| **Ô hai trạng thái** | Bấm bật, bấm lại tắt. Mỗi mặt có icon và màu riêng, nhìn từ xa là biết mic đang bật hay tắt. |
| **113 icon vector** | Chọn icon cho từng ô, nét ở mọi kích thước. Hoặc dùng icon thật của ứng dụng. |
| **Nhiều trang** | Vuốt ngang để đổi. Mỗi trang 10 hoặc 15 ô, tuỳ bố cục 5×2 hay 5×3. |
| **Điều khiển nhạc** | Thanh media cố định dưới màn hình, không tốn ô nào. |
| **Bật máy từ xa** | Bật PC kể cả sau khi đã tắt hẳn (Wake-on-LAN). Khi máy đang chạy: khoá, ngủ, khởi động lại, tắt máy. |

Ai dùng hợp: người livestream cần đổi cảnh và tắt mic nhanh, người làm việc
nhiều cửa sổ, hoặc bất kỳ ai cắm thiết bị vào TV và ngồi xa bàn phím.

---

## Cách hoạt động

```
   Điện thoại Android            Cùng mạng Wi-Fi              Thiết bị Windows
  ┌──────────────────┐                                    ┌──────────────────┐
  │   HeDeck (app)   │ ──── WebSocket ws://<ip>:8787 ────▶│  HeDeck Agent    │
  │  lưới ô, macro   │                                    │  mở app, focus   │
  │  media, âm lượng │ ◀─── trạng thái mỗi 1,5 giây ──────│  cửa sổ, gõ phím │
  └──────────────────┘                                    └──────────────────┘
```

Cần **hai phần**: app trên điện thoại và agent chạy nền trên thiết bị. Điện thoại
không tự mở được ứng dụng trên máy tính, nên agent là bắt buộc.

---

## Yêu cầu

**Thiết bị**
- Windows 10 hoặc 11
- Dùng bản tải sẵn (`HeDeckAgent.exe`) thì không cần cài gì thêm. Chỉ khi chạy
  agent từ mã nguồn mới cần [Python 3.10+](https://www.python.org/downloads/)
  — nhớ tick *Add python.exe to PATH* lúc cài

**Điện thoại**
- Android 7.0 trở lên — hoặc iPhone/iPad dùng bản web qua Safari
- Cùng mạng Wi-Fi với thiết bị

**Chỉ cần nếu bạn tự build từ mã nguồn**
- [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) — giải nén vào `C:\flutter`, tránh thư mục có dấu cách
- [Android Studio](https://developer.android.com/studio) để có Android SDK

---

## Cài đặt

**Cách nhanh nhất:** tải APK và agent `.exe` dựng sẵn ở
[**trang tải HeDeck**](https://thanghetanty.github.io/HeDeck/) hoặc trang
[**Releases**](https://github.com/ThangHeTanTy/HeDeck/releases/latest), làm
theo [`docs/CAI_DAT.md`](docs/CAI_DAT.md). Không cần Python hay Flutter, và
cập nhật được ngay trong app (⚙ → **Kiểm tra cập nhật**) lẫn cửa sổ agent
(**Xem và cập nhật**).

<p align="center">
  <img src="docs/images/qr-tai-hedeck.png" width="200" alt="Mã QR mở trang tải HeDeck"><br>
  <sub>Quét bằng điện thoại để mở trang tải bản mới nhất</sub>
</p>

Phần dưới đây là cách chạy từ mã nguồn, dành cho người muốn sửa code.

### Bước 1 — Chạy agent trên thiết bị

```
agent\run_agent.bat
```

Lần đầu mất khoảng một phút để tự tạo môi trường ảo và cài thư viện. Windows
Firewall sẽ hỏi — chọn **Cho phép ở mạng riêng (Private networks)**.

Cửa sổ agent hiện ra với **địa chỉ IP**, **mã ghép cặp 6 số** (nút **Mã
mới** khi hết hạn), số điện thoại đã ghép, nút **Gỡ chặn IP**, **Xoá điện
thoại đã ghép** và khung log.

**Bấm X chỉ ẩn cửa sổ** — agent vẫn chạy ngầm, icon HeDeck nằm ở khay hệ
thống (mũi tên **^** góc phải thanh tác vụ). Bấm icon để mở lại cửa sổ;
**chuột phải → Thoát HeDeck Agent** mới tắt hẳn. Mở agent lần nữa khi nó đang
chạy thì cửa sổ cũ hiện lên, không chạy agent thứ hai. Log còn được ghi ở
`%USERPROFILE%\.hedeck\agent.log`.

Muốn kiểu cửa sổ lệnh như bản cũ (gõ Enter/U/D/C): `run_agent.bat --console`.

### Bước 2 — Cài app lên điện thoại

Cắm điện thoại đã bật [gỡ lỗi USB](https://developer.android.com/studio/debug/dev-options),
rồi nháy đúp ở thư mục gốc:

```
setup_app.bat      (lần đầu trên mỗi máy)
CHAY_APP.bat       (những lần sau)
```

Muốn có file APK cài độc lập, không cần cáp:

```
BUILD_APK.bat
```

File nằm ở `flutter_app\build\app\outputs\flutter-apk\app-release.apk`.

### Bước 3 — Ghép cặp

Mở app, nhập địa chỉ IP và mã 6 số ở Bước 1, bấm **Ghép cặp**. Xong.

Mã dùng một lần và hết hạn sau 5 phút. Sau khi ghép, điện thoại tự kết nối ở
những lần mở app sau — kể cả khi router đổi IP của thiết bị.

---

## Dùng hàng ngày

### Thao tác

| Làm gì | Được gì |
|---|---|
| Chạm ô ứng dụng chưa chạy | Mở app rồi đưa ra trước |
| Chạm ô đang chạy | Thu nhỏ cửa sổ |
| Chạm ô app có nhiều cửa sổ | Xoay vòng qua từng cửa sổ |
| Chạm **ô số** trên ô (từ 2 cửa sổ) | Ra đúng cửa sổ đó; số tô xanh đặc là cửa sổ đang ở trước, chạm lại để thu nhỏ |
| Giữ ô số, hoặc chạm **+N** | Danh sách cửa sổ kèm tiêu đề, có nút đóng từng cái |
| **Giữ 3 giây** ô đang chạy | Tắt hẳn app, viền đỏ chạy dần làm đồng hồ đếm |
| Giữ ô chưa chạy, macro, media | Mở màn hình sửa ô |
| Vuốt trái phải | Đổi trang |
| Nút bút chì | Bật chế độ sửa, chạm ô nào cũng là sửa |
| Nút cộng ở thanh dưới | Thêm ô vào chỗ trống, hết chỗ thì tự tạo trang mới |
| Chạm logo chú hề | Mở menu tuỳ chọn |

### Màu viền ô

| Viền | Nghĩa |
|---|---|
| Không viền | Chưa mở |
| **Tím** | Vừa bấm mở, đang chờ cửa sổ hiện ra |
| **Xanh lục** | Đang chạy |
| **Đỏ chạy dần** | Đang giữ để tắt |
| Nền sáng + viền màu | Ô hai trạng thái đang ở mặt phụ |

### Tạo ô

Chạm dấu cộng → chọn loại ô:

- **Ứng dụng** — chọn từ danh sách app trên thiết bị
- **Macro** — nhập tổ hợp phím, nhiều bước thì ngăn bằng dấu phẩy: `win+d, alt+tab`
- **Media** — phát, tạm dừng, bài kế, âm lượng chung
- **Âm lượng** — chỉnh tiếng của đúng một app, mỗi lần bấm đổi 5%
- **Chế độ** — danh sách app cần mở hoặc đóng, chạy lần lượt khi bấm
- **Thư mục** — chứa cả một trang ô con, chạm để mở
- **Trang web** — mở địa chỉ bằng trình duyệt mặc định
- **Đoạn văn** — gõ sẵn một đoạn chữ có dấu vào ô đang chọn
- **Hệ thống** — mic, đổi loa/tai nghe, độ sáng, chủ đề sáng/tối
- **OBS** — cảnh, phát, ghi, tắt tiếng nguồn, ẩn/hiện nguồn
- **Hẹn giờ** — đếm ngược hoặc Pomodoro; chạm chạy/dừng, giữ để đặt lại
- **Số liệu** — nhiệt độ, tải CPU/GPU, FPS hiện thẳng trên ô
- **Plugin** — hành động từ plugin Python trên máy tính ([PLUGIN.md](docs/PLUGIN.md))

Macro giờ mỗi dòng một bước: tổ hợp phím, `wait:500` (chờ 0,5 giây) hoặc
`text:xin chào`. Bấm **Ghi từ bàn phím máy tính** để gõ trên PC rồi Esc là có
macro.

App quét không ra thì mở nó trên PC, rồi trong màn hình sửa ô chọn
**Chọn từ cửa sổ đang mở trên PC**. App được thêm vào danh sách và giữ lại cả
khi quét lại.

Rồi đặt tên (không bắt buộc), chọn icon và màu. Bật **Ô hai trạng thái** nếu
muốn bấm bật bấm tắt.

### Bố cục

<img src="docs/images/deck-5x3.png" width="560" alt="Bố cục 5x3">

Vào bánh răng để đổi giữa **5×2** (10 ô, ô lớn) và **5×3** (15 ô, ô nhỏ hơn).
Đổi qua lại không mất dữ liệu — mỗi trang luôn giữ đủ 15 chỗ. Cả hai bố cục
đều lấp kín màn hình: ô giãn thành hình chữ nhật theo chỗ trống, không bị ép
vuông rồi dồn vào giữa.

Bấm ✎ để sửa: **giữ và kéo** một ô để đổi chỗ, thả lên chấm trang để chuyển
sang trang khác. Lỡ xoá ô hay xoá trang thì bấm **Hoàn tác** ngay trên thông báo.
Thích dùng chuột thì mở cửa sổ HeDeck trên máy tính → **Sửa bố cục**.

### Giao diện: chủ đề, hình nền, kiểu ô

Bánh răng → **Giao diện**. Nút trượt mặt trăng / mặt trời đổi nhanh giữa tối và
sáng; bấm vào chữ *Giao diện* để mở trang tuỳ chỉnh:

- **Chủ đề**: Đá xám (mặc định), Đen tuyền (màn OLED tắt hẳn điểm ảnh, đỡ tốn
  pin), Xanh đêm, Tím mận, Rừng đêm, Sáng, Kem ấm. Nút trượt nhớ chủ đề bạn
  chọn gần nhất cho mỗi bên tối / sáng.
- **Màu nhấn**: theo chủ đề, hoặc tự chọn một trong tám màu.
- **Ô**: nổi khối hoặc phẳng; luôn hiện tên ứng dụng hay chỉ icon.
- **Hình nền** của trang đang mở: tám dải màu có sẵn hoặc ảnh trong điện thoại,
  kèm thanh *Làm dịu hình nền* để chữ dễ đọc.
- **Chạy 90/120 Hz** nếu màn hình có (chỉ bản Android).

**Ảnh hoặc GIF làm icon**: sửa ô → *Dùng ảnh hoặc GIF của bạn*, bật *Phủ kín cả
ô* nếu muốn ảnh tràn hết ô. Ảnh lưu trên điện thoại và có bản sao trên máy
tính, nên cài lại app hay ghép thêm điện thoại vẫn còn. GIF tối đa 4 MB.

### Ngôn ngữ

Bánh răng → *Ngôn ngữ · Language* → chọn 🇻🇳 Tiếng Việt hoặc 🇬🇧 English. Chưa
ghép cặp thì bấm nút 🌐 ở góc trên màn hình ghép cặp. Lần cài đầu app tự theo
ngôn ngữ của điện thoại. Thông báo lỗi do agent trên máy tính gửi về vẫn là
tiếng Việt.

---

## Tự đổi trang theo app đang dùng

Bánh răng → **Tự mở trang này khi…** → chọn app (hoặc *màn hình desktop*). Ví
dụ trang **Game** gắn với Liên Minh và VALORANT, trang **Làm việc** gắn với
desktop. Trang đã gắn có dấu ⚡ cạnh tên ở thanh dưới.

Deck chỉ đổi trang lúc bạn **chuyển sang app khác** trên thiết bị — tự vuốt
sang trang khác thì nó để yên, không giành lại. Đang sửa bố cục hoặc đang mở
màn hình khác thì cũng không đổi. Tắt hẳn bằng công tắc *Tự đổi trang theo app
đang dùng* trong cùng menu.

## Touchpad và bàn phím ảo

Nút chuột 🖱 trên thanh trên cùng.

| Cử chỉ | Được gì |
|---|---|
| Một ngón kéo | Di chuột, vuốt nhanh thì con trỏ đi xa |
| Một ngón chạm | Chuột trái |
| Hai ngón chạm / ba ngón chạm | Chuột phải / chuột giữa |
| Hai ngón kéo | Cuộn dọc và ngang |
| Giữ yên một ngón rồi kéo | Kéo thả (viền tím khi đang giữ chuột) |

Nút ⌨ mở bàn phím: chữ gõ hiện thẳng trên thiết bị, kể cả tiếng Việt Telex/VNI
(gõ trên điện thoại, máy tính nhận chữ đã có dấu — không cần bật Unikey). Hàng
phím nhanh: Esc, Tab, mũi tên, Ctrl+C/V/Z, Alt+Tab, Win+D… Tốc độ con trỏ
chỉnh ở nút đồng hồ. Đặt `ALLOW_REMOTE_INPUT = False` trong `agent.py` để
chặn tính năng này.

---

## Đo hiệu năng khi chơi game

Nút ❤ (biểu tượng nhịp tim) trên thanh trên cùng. Xoay ngang để xem ba cột
FPS · CPU · GPU cùng lúc. Cập nhật mỗi giây, có đường xu hướng 60 giây. Agent
chỉ đo khi tab này đang mở, rời tab là thôi đo.

| Thông số | Cần gì |
|---|---|
| Tải CPU từng luồng, RAM, mạng | Không cần gì thêm |
| GPU NVIDIA: nhiệt độ, tải, VRAM, xung, công suất, quạt | Không cần gì thêm (đọc qua driver NVIDIA) |
| **FPS, 1% low, frametime** | **RivaTuner Statistics Server** — cài kèm [MSI Afterburner](https://www.msi.com/Landing/afterburner/graphics-cards). Mở RTSS trước khi vào game |
| **Nhiệt độ, xung, công suất CPU** | **[LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor)** chạy quyền Administrator, bật *Options → Remote Web Server → Run* |

Windows không có cách chung nào để đọc FPS hay nhiệt độ CPU, nên hai thứ cuối
phải nhờ phần mềm chuyên dụng — cũng chính là bộ mà các cửa hàng dùng khi test
máy. Thiếu phần nào thì ô đó hiện gạch ngang kèm lời nhắc, phần còn lại vẫn
chạy. *1% low* là FPS trung bình của 1% khung hình chậm nhất: FPS cao mà 1% low
thấp nghĩa là game bị giật.

---

## Bật và tắt máy từ xa

Nút **⏻** trên thanh trên cùng. Máy đang chạy: Khoá · Ngủ · Khởi động lại ·
Tắt máy. Máy đã tắt: nút chuyển xanh lá, bấm là **Bật máy** bằng Wake-on-LAN.

Cần làm một lần: cắm **dây LAN** cho PC, chỉnh hai mục trong BIOS, chạy
`agent\CAI_BAT_MAY_TU_XA.bat` và `agent\TU_CHAY_CUNG_WINDOWS.bat`. Hướng dẫn
từng bước, kèm đường dẫn BIOS cho main MSI B760:
[`docs/BAT_MAY_TU_XA.md`](docs/BAT_MAY_TU_XA.md).

---

## Bảo mật

Ba tầng độc lập nhau:

1. **Chỉ mạng nội bộ.** Agent từ chối mọi kết nối từ ngoài dải IP nội bộ, kể cả
   khi có ai đó mở cổng ra Internet.
2. **Phát hiện IP lạ.** Sai mã 5 lần thì khoá tạm 15 phút; tái phạm 3 lần thì
   chặn vĩnh viễn. Cảnh báo hiện thẳng trên cửa sổ agent kèm địa chỉ IP.
3. **Chữ ký một chiều.** Điện thoại sinh cặp khoá Ed25519; khoá bí mật không
   bao giờ rời khỏi máy. Thiết bị chỉ giữ khoá công khai, nên đọc trộm file cấu
   hình trên thiết bị cũng không giả mạo được điện thoại.

Ngoài ra, điện thoại **chỉ gửi mã định danh ứng dụng**, không bao giờ gửi đường
dẫn hay lệnh shell. Kể cả khi vượt được cả ba tầng, kẻ tấn công chỉ mở được đúng
những app đã có sẵn trong danh mục trên thiết bị.

**Giới hạn cần biết:** kênh truyền là `ws://` chưa mã hoá. Người cùng mạng có
thể thấy bạn mở app nào, dù không thể tự mở app. Ở mạng nhà thì chấp nhận được,
ở Wi-Fi công cộng thì không nên dùng.

---

## Xử lý sự cố

<details>
<summary><b>Cài APK lên điện thoại thật: mở ra trắng xoá, không thấy logo</b></summary>

Bản cũ chờ đọc cấu hình và nạp khoá xong mới vẽ khung hình đầu tiên — một bước
treo là đứng trắng mãi. Từ bản này logo hiện ngay; bước nào hỏng hoặc treo quá
10–20 giây thì màn hình ghi rõ **tên bước và lỗi**, kèm nút *Thử lại*.

Build lại bằng `BUILD_APK.bat` (đã tắt R8 — trình rút gọn mã của bản release
từng cắt nhầm phần plugin dùng để lưu dữ liệu). Nếu vẫn lỗi, cắm cáp và chạy
bản release để xem log ngay trên máy tính:

```
CHAY_APP.bat --release
```

Tìm các dòng `HeDeck: khởi động — …`: dòng cuối cùng cho biết app dừng ở đâu.
Không có dòng nào và màn hình vẫn trắng nghĩa là lỗi vẽ đồ hoạ — thử
`flutter run --release --no-enable-impeller` để kiểm tra.
</details>

<details>
<summary><b>Cập nhật code xong mà không thấy tính năng mới</b></summary>

Pull code chỉ thay file trên ổ đĩa, **chương trình đang chạy vẫn là bản cũ**:

1. **Agent:** chuột phải icon HeDeck ở khay → **Thoát HeDeck Agent** (bản cũ
   chạy trong cửa sổ lệnh thì Ctrl+C), rồi chạy lại `agent\run_agent.bat`.
   Dòng đầu log phải ghi đúng phiên bản mới, ví dụ `HeDeck Agent v6`. Bấm X
   **không** tắt agent, chỉ ẩn xuống khay. Nếu đang dùng `HeDeckAgent.exe` tự
   đóng gói thì phải chạy `build_exe.bat` lại.
2. **App:** build và cài lại (`CHAY_APP.bat`, hoặc Run trong Android Studio).
   Hot reload không đủ khi code dịch vụ thay đổi.

App tự phát hiện agent cũ: thanh trên cùng báo vàng *Agent trên thiết bị là
bản cũ*, và menu tuỳ chọn ghi phiên bản agent đang chạy.
</details>

<details>
<summary><b>App không kết nối được</b></summary>

Kiểm tra theo thứ tự:

1. Cửa sổ agent còn mở không
2. Hai máy có **cùng một mạng Wi-Fi** không — cẩn thận mạng khách, và router
   phát hai SSID riêng cho 2.4 GHz với 5 GHz
3. Windows Firewall đã cho phép Python ở mạng riêng chưa
4. IP của thiết bị có đổi không — bấm nút **↻** trên thanh trên của app

App tự thử lại mãi, tối đa 20 giây một lần, và tự dò lại địa chỉ mới bằng mDNS
sau vài lần hụt.
</details>

<details>
<summary><b>Danh sách ứng dụng trống, hoặc kẹt ở "Đang lấy danh sách"</b></summary>

Xem cửa sổ agent có dòng `Danh sách sẵn sàng: N ứng dụng` chưa. Nếu chưa, chạy
công cụ chẩn đoán:

```
cd agent
.\.venv\Scripts\python.exe kiem_tra_quet.py
```

Nó đi qua 8 bước và in ra bước nào hỏng kèm nguyên nhân.
</details>

<details>
<summary><b>Ứng dụng mở nhưng không nhảy ra trước</b></summary>

App đó chạy quyền quản trị. Chạy agent bằng quyền Administrator là được.
</details>

<details>
<summary><b>Không thấy ứng dụng nào đó trong danh sách</b></summary>

Agent tìm ở bốn nơi, theo thứ tự:

1. **Game từ launcher** — Riot Client (Liên Minh, Đấu Trường Chân Lý,
   VALORANT…), Steam, Epic Games. Đọc thẳng dữ liệu của launcher nên không
   cần shortcut.
2. **Start Menu** — shortcut `.lnk` và `.url`.
3. **Desktop** — nhiều game chỉ tạo shortcut ở đây.
4. **`%USERPROFILE%\.hedeck\them_ung_dung.json`** — danh sách tự thêm. File
   mẫu được tạo sẵn ở lần quét đầu; sửa xong bấm *Quét lại ứng dụng* trên
   điện thoại. Danh sách này không bị mất khi quét lại.

Cửa sổ agent in ra mỗi nguồn tìm được bao nhiêu app.
</details>

<details>
<summary><b>Icon một số app bị mờ</b></summary>

File `.exe` của app đó chỉ nhúng icon nhỏ. Kiểm tra bằng `kiem_tra_quet.py`,
bước 8 in độ phân giải từng app. Với những app dưới 128px, cách duy nhất để nét
hơn là chọn icon vector từ thư viện trong màn hình sửa ô.
</details>

<details>
<summary><b>Ghép cặp báo "Thiếu khoá công khai"</b></summary>

Màn hình ghép cặp có dòng *Khoá điện thoại XXXX:XXXX:XXXX* ngay trên nút bấm.
Hiện vân tay là khoá đã có; hiện chữ đỏ nghĩa là khâu tạo khoá hỏng, và thông
báo lúc bấm Ghép cặp sẽ nói rõ lý do.
</details>

<details>
<summary><b>Lỗi build Kotlin trên Windows</b></summary>

Các thông báo `different roots`, `Could not close incremental caches`, hoặc
`Storage is already registered` đều thuộc một nhóm lỗi của Kotlin trên Windows,
không liên quan tới HeDeck. Chạy:

```
CHAY_APP.bat
```

Nó cấu hình Gradle ở **cấp máy** (`%USERPROFILE%\.gradle\gradle.properties`) và
dừng daemon cũ trước khi build. Cấu hình cấp máy tồn tại độc lập với project nên
có hiệu lực cả khi bạn xoá `android/` hay đổi thư mục.

Lỗi khác thì thử `SUA_LOI_ANDROID.bat`, `SUA_LOI_PLUGIN.bat`,
`SUA_LOI_KHAC_O_DIA.bat`.
</details>

<details>
<summary><b>Màn hình đen sau khi logo chạy xong</b></summary>

Nếu màn đen xuất hiện **đúng lúc vòng tối lan hết màn hình**, đó là lỗi ở màn
hình mở đầu, đã sửa từ bản này. Cập nhật mã nguồn rồi chạy lại.

Log sẽ in `HeDeck: bỏ màn hình mở đầu (hoạt ảnh xong)` khi nó kết thúc bình
thường, hoặc `(hết thời gian chờ)` khi lưới an toàn phải can thiệp.
</details>

<details>
<summary><b>Màn hình đen ngay từ đầu, log không báo lỗi gì</b></summary>

Thử tắt Impeller — trình vẽ mới của Flutter, đôi khi không vẽ được trên GPU ảo:

```powershell
flutter run --no-enable-impeller
```

Hết đen nghĩa là do Impeller. Trên máy ảo, đổi **Graphics** sang
**Hardware - GLES 2.0** trong Device Manager thường giải quyết được gốc rễ.

Lưu ý: cờ này sắp bị Flutter gỡ bỏ, nên đừng dựa vào nó lâu dài. Nếu bạn phát
hiện tình huống nào Impeller vẽ sai, hãy báo cho Flutter — thường là một API vẽ
cụ thể không được hỗ trợ, tránh dùng API đó là xong. HeDeck từng vấp phải điều
này với `MaskFilter.blur` trong logo, và đã thay bằng cách xếp lớp.
</details>

<details>
<summary><b>Test trên máy ảo Android</b></summary>

Máy ảo không thấy được mạng LAN của thiết bị. Mở cửa sổ PowerShell thứ hai:

```powershell
adb reverse tcp:8787 tcp:8787
```

Rồi trong app nhập IP `127.0.0.1` thay vì `192.168.x.x`. Chạy lại lệnh này mỗi
khi khởi động lại máy ảo.
</details>

---

## Cấu trúc thư mục

```
hedeck/
├── CHAY_APP.bat           chạy app lên thiết bị
├── setup_app.bat          dựng project Android lần đầu
├── BUILD_APK.bat          xuất APK bản phát hành
├── BUILD_WEB.bat          build bản web cho agent phục vụ (iPhone, iPad)
├── SUA_LOI_*.bat          các script sửa lỗi môi trường
├── DON_DEP.bat            xoá file thừa sót lại từ bản cũ
├── PHAT_HANH.bat          gắn thẻ phiên bản, GitHub tự build và đăng Release
├── TAO_KHOA_KY.bat        tạo khoá ký APK (làm một lần)
├── .github/workflows/     build và phát hành trên GitHub Actions
├── agent/                 phần chạy trên thiết bị Windows
│   ├── run_agent.bat
│   ├── agent.py           server WebSocket, ghép cặp, xác thực
│   ├── win_control.py     mở app, focus cửa sổ, gõ phím
│   ├── catalog.py         quét Start Menu, Desktop
│   ├── launchers.py       tìm game từ Riot, Steam, Epic
│   ├── icon_source.py     lấy icon độ phân giải gốc
│   ├── app_volume.py      âm lượng riêng từng app
│   ├── power.py           tắt/ngủ/khoá máy, thông tin Wake-on-LAN
│   ├── remote_input.py    touchpad, bàn phím ảo
│   ├── perf.py            đo FPS, nhiệt độ, tải CPU/GPU
│   ├── updater.py         kiểm tra và cài bản agent mới từ GitHub
│   ├── tray_ui.py         cửa sổ agent và icon ở khay hệ thống
│   ├── web_ui.py          phục vụ bản web (iPhone, iPad) trên cổng 8787
│   ├── remote.py          dùng từ xa qua Tailscale
│   ├── screen.py          chụp màn hình gửi về touchpad
│   ├── instance.py        chỉ cho một agent chạy mỗi lúc
│   ├── CAI_BAT_MAY_TU_XA.bat   cấu hình Windows cho Wake-on-LAN
│   ├── TU_CHAY_CUNG_WINDOWS.bat agent tự chạy khi đăng nhập
│   ├── GO_CAI_DAT.bat     gỡ sạch agent (cùng go_cai_dat.ps1)
│   ├── security.py        chặn IP lạ, chữ ký Ed25519
│   └── kiem_tra_*.py      công cụ tự kiểm tra và chẩn đoán
├── flutter_app/lib/       phần chạy trên điện thoại
├── android_patch/         script cấu hình Android và Gradle
├── tools/                 vẽ logo, script phát hành và ký APK
└── docs/KY_THUAT.md       tài liệu kỹ thuật chi tiết
```

---

## Đóng góp và phát triển

Các tài liệu đi kèm:

- [`docs/BAT_DAU.md`](docs/BAT_DAU.md) — hướng dẫn cài đặt chi tiết từng bước,
  dành cho người chưa từng dùng Flutter
- [`docs/KY_THUAT.md`](docs/KY_THUAT.md) — giao thức, kiến trúc, quyết định
  thiết kế và lý do đằng sau từng lựa chọn
- [`docs/TU_XA.md`](docs/TU_XA.md) — dùng từ xa qua Internet: Tailscale, trạm
  bật máy, xem màn hình trong touchpad
- [`docs/PHAT_HANH.md`](docs/PHAT_HANH.md) — phát hành bản mới lên GitHub,
  khoá ký APK, cách cập nhật tự động hoạt động

Trước khi gửi thay đổi cho phần agent, chạy bộ tự kiểm tra:

```
cd agent
python kiem_tra_agent.py
```

Nó đọc mã nguồn bằng AST và bắt những lỗi mắt người dễ bỏ sót: một tác vụ nền
khai báo rồi nhưng chưa được khởi động, một phương thức không ai gọi, một lệnh
thiếu nhánh xử lý.

**Hướng phát triển còn bỏ ngỏ:** kết nối Bluetooth, nâng lên
`wss://` có mã hoá, ô nhiều bước có độ trễ, ô nguồn đặt thẳng trên lưới,
bật máy từ ngoài mạng nhà qua một thiết bị trung chuyển.

---

## Tác giả

**Hề IT**

Tên HeDeck ghép từ **Hề** và **Deck**, nên logo là một chú hề.

---

## Giấy phép

Chưa chọn giấy phép. Nếu bạn định công khai mã nguồn, cân nhắc thêm file
`LICENSE` — [MIT](https://choosealicense.com/licenses/mit/) là lựa chọn phổ biến
và dễ hiểu cho dự án kiểu này.
