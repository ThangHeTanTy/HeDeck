# Màn hình phụ

Điện thoại hiện một **cửa sổ** hoặc một **màn hình** của máy tính, chạm thẳng
lên hình để điều khiển như màn hình cảm ứng. Mở bằng nút **📡 Màn hình phụ**
trên thanh trên của deck (bấm ☰ nếu đang thu gọn).

Cần HeDeck trên máy tính từ bản có màn hình phụ trở lên. Bản cũ thì app báo
*Cập nhật HeDeck trên máy tính*.

## Ba cách dùng

| | Màn hình mở rộng | Cửa sổ | Màn hình có sẵn |
|---|---|---|---|
| Hiện gì | Một **màn hình mới** của Windows, chỉ có trên điện thoại | Đúng một cửa sổ: Discord, OBS, Spotify… | Một màn hình đang có (màn chính, màn rời) |
| Windows thấy | Có trong **Settings → Display**, kéo chuột và cửa sổ sang được | Không đổi gì | Không đổi gì |
| Cần cài gì | Driver màn hình ảo của Parsec — **một lần** | Không | Không |

Chọn cửa sổ thì vẫn thấy cửa sổ đó khi nó bị cửa sổ khác che trên máy tính.
Chạm vào thì cửa sổ được đưa ra trước rồi mới nhấp.

App nhớ lựa chọn: lần sau mở lại là vào thẳng màn hình/cửa sổ đó (cửa sổ được
nhớ theo chương trình, ví dụ Discord).

## Thao tác

| Làm gì | Được gì |
|---|---|
| Chạm | Nhấp chuột trái. Chạm nhanh hai lần: nhấp đúp |
| Kéo một ngón | Cuộn, như vuốt trên điện thoại |
| Giữ yên rồi thả | Chuột phải |
| Giữ yên rồi kéo | Kéo thả (kéo file, kéo thanh trượt, chọn chữ) |
| Chụm / mở hai ngón | Phóng to vùng quanh con trỏ, nét như ảnh gốc |
| Nút 📡 góc trái trên | Đổi màn hình/cửa sổ, bỏ phóng to, về deck |

Gõ chữ: dùng bàn phím trong **touchpad** (nút chuột), chữ gõ vào cửa sổ đang
được chọn.

## Màn hình mở rộng (màn hình thứ hai thật)

Điện thoại thành **màn hình thứ hai của Windows**: có trong Settings → Display,
di chuột sang được, kéo cửa sổ qua lại giữa hai màn hình như cắm thêm màn hình
rời.

**Cài một lần** — chọn một trong hai:
- Trên điện thoại: **Màn hình phụ** → **Biến điện thoại thành màn hình thứ
  hai** → **Cài trên máy tính**; hoặc
- Trên cửa sổ HeDeck ở máy tính: bấm **Cài màn hình mở rộng**.

Máy tính hiện hộp hỏi quyền Administrator → bấm **Yes**. Một cửa sổ PowerShell
tải driver màn hình ảo từ máy chủ của Parsec, **kiểm tra chữ ký số** rồi cài im
lặng (khoảng nửa phút), kèm sẵn vài độ phân giải hợp với điện thoại.

**Dùng:** điện thoại → **Màn hình phụ** → **Biến điện thoại thành màn hình thứ
hai**. Agent cắm một màn hình mới vào Windows, chọn độ phân giải hợp với điện
thoại, và điện thoại hiện màn hình đó. Màn hình mới nằm **bên phải** màn hình
chính; muốn đặt bên trái/trên/dưới thì kéo khung của nó trong Settings → Display
(Windows nhớ vị trí cho lần sau).

- Thoát màn hình phụ trên điện thoại → agent **rút** màn hình đó ra, các cửa sổ
  trên nó tự về màn hình chính. Không để lại màn hình "ma" lúc không dùng.
- Điện thoại mất kết nối (tắt màn hình, mất Wi-Fi) → agent chờ 20 giây rồi mới
  rút, kết nối lại kịp thì dùng tiếp.
- Tắt agent → driver tự rút màn hình sau khoảng một giây.
- Chữ quá nhỏ: Settings → Display → chọn màn hình mới → **Scale** 125–150%.

## Độ mượt

Hình gửi dạng ảnh nén, chỉ gửi khi có thay đổi. Qua Wi-Fi nhà (nên dùng
5 GHz) khoảng **15–25 khung/giây**: thoải mái cho chat, nhạc, OBS, theo dõi máy,
đọc tài liệu. **Video và game** trên màn hình phụ sẽ giật — chưa phải mục đích
của chế độ này.

Độ nét chỉnh trong touchpad (nút chất lượng), dùng chung cho màn hình phụ. Mặc
định: *Nét* ở nhà, *Vừa* khi ở xa qua Tailscale.

## Sự cố

| Hiện tượng | Cách xử lý |
|---|---|
| Bấm cài mà không thấy hộp hỏi quyền | Hộp hỏi có thể nằm sau cửa sổ khác: xem thanh tác vụ của máy tính. |
| Cửa sổ cài báo *chữ ký số không hợp lệ* | Tệp tải về bị hỏng hoặc bị chặn giữa đường: thử lại; vẫn lỗi thì gửi ảnh chụp cửa sổ đó. |
| Báo *Windows không cho agent điều khiển màn hình ảo* | Chạy HeDeck Agent bằng quyền Administrator (chuột phải → Run as administrator). |
| Báo *Windows chưa bật màn hình mới* | Settings → Display → chọn màn hình mới → **Extend these displays**. |
| Chạm vào hình không có tác dụng ở một cửa sổ | Cửa sổ đó chạy bằng quyền Administrator (Task Manager, một số game/launcher): Windows không cho app thường điều khiển nó. Chạy HeDeck Agent bằng quyền Administrator nếu cần. |
| Chọn cửa sổ mà hình đen | Một số app (game, video có DRM) không cho chụp. Chọn màn hình thay vì cửa sổ. |
| Báo *Cửa sổ này đã đóng* | App đã tắt; chọn lại trong danh sách. |
| Chạm lệch chỗ | Cập nhật HeDeck trên máy tính lên bản mới nhất (bản cũ tính sai khi các màn hình có tỉ lệ phóng khác nhau). |
