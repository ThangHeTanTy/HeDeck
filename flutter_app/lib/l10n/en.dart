// Bản dịch tiếng Anh, tra theo đúng câu tiếng Việt trong code.
// Sinh bằng script lúc thêm tiếng Anh; thêm câu mới thì thêm tay vào đây.
// Câu nào thiếu thì t() tự hiện nguyên tiếng Việt, không bao giờ hiện trống.

const en = <String, String>{
  'Giao diện':
      'Appearance',
  'Tối · mặt trăng':
      'Dark · moon',
  'Sáng · mặt trời':
      'Light · sun',
  'Trang {0}':
      'Page {0}',
  'HeDeck gặp lỗi khi dựng giao diện':
      'HeDeck hit an error while building the screen',
  '"{0}" không xong sau {1} giây':
      '"{0}" did not finish after {1} seconds',
  'Đọc cấu hình đã lưu':
      'Reading saved settings',
  'Nạp khoá điện thoại':
      'Loading phone key',
  'Tính vân tay khoá':
      'Computing key fingerprint',
  'Xoá ghép cặp cũ':
      'Clearing old pairing',
  'Không khởi động được ở bước: {0}':
      'Could not start at step: {0}',
  'Thử lại':
      'Try again',
  'Lặp lại nhiều lần thì chụp màn hình này gửi Hề IT.':
      'If this keeps happening, send a screenshot of this screen to Hề IT.',
  'Làm việc':
      'Work',
  'Giải trí':
      'Play',
  'Phát / Tạm dừng':
      'Play / Pause',
  'Bài kế':
      'Next track',
  'Bài trước':
      'Previous track',
  'Dừng':
      'Stop',
  'Tăng âm lượng':
      'Volume up',
  'Giảm âm lượng':
      'Volume down',
  'Tắt tiếng':
      'Mute',
  'Tăng âm lượng app':
      'App volume up',
  'Giảm âm lượng app':
      'App volume down',
  'Tắt tiếng app':
      'Mute app',
  'Chưa kết nối tới thiết bị':
      'Not connected to the device',
  'Đang chạy chế độ…':
      'Running mode…',
  'Đang chạy "{0}"…':
      'Running "{0}"…',
  'Ứng dụng':
      'App',
  'Đã tắt {0}':
      'Closed {0}',
  '{0} · {1} cửa sổ':
      '{0} · {1} windows',
  'Chỉ còn một cửa sổ — chạm vào ô để mở nó.':
      'Only one window left — tap the tile to open it.',
  'Ứng dụng đã đóng hết.':
      'The app has closed all its windows.',
  '(không có tiêu đề)':
      '(no title)',
  'Đang ở trước':
      'In front',
  'Đóng cửa sổ này':
      'Close this window',
  'Nguồn · {0}':
      'Power · {0}',
  'Bật máy':
      'Turn on',
  'Wake-on-LAN tới {0}':
      'Wake-on-LAN to {0}',
  'Chưa biết địa chỉ MAC. Kết nối một lần lúc máy đang bật, hoặc nhập tay bên dưới.':
      'MAC address unknown. Connect once while the PC is on, or enter it below.',
  'Khoá máy':
      'Lock',
  'Ngủ':
      'Sleep',
  'Khởi động lại':
      'Restart',
  'Tắt máy':
      'Shut down',
  'Địa chỉ MAC để bật máy':
      'MAC address for waking',
  'Đã khoá máy':
      'Locked',
  'Máy đang đi ngủ…':
      'Going to sleep…',
  'Đang khởi động lại…':
      'Restarting…',
  'Đang tắt máy…':
      'Shutting down…',
  'Chưa có địa chỉ MAC của máy tính':
      'The computer\'s MAC address is not set',
  'Không gửi được — điện thoại có đang nối Wi-Fi nhà không?':
      'Could not send — is the phone on the home Wi-Fi?',
  'Gửi tín hiệu bật máy lỗi: {0}':
      'Wake signal failed: {0}',
  'Đã gửi tín hiệu bật máy. Windows cần khoảng 20–60 giây để lên.':
      'Wake signal sent. Windows needs about 20–60 seconds to start.',
  'Khởi động lại máy?':
      'Restart the computer?',
  'Tắt máy?':
      'Shut down the computer?',
  'Máy sẽ khởi động lại ngay.':
      'The computer will restart right away.',
  'Máy sẽ tắt hẳn. Bật lại bằng nút nguồn trên HeDeck nếu đã cài Wake-on-LAN.':
      'The computer will power off completely. Turn it back on with the power button in HeDeck if Wake-on-LAN is set up.',
  'Buộc đóng app chưa lưu':
      'Force-close unsaved apps',
  'Không chọn thì Windows có thể dừng lại hỏi lưu file.':
      'If unchecked, Windows may stop and ask to save files.',
  'Huỷ':
      'Cancel',
  'Địa chỉ MAC':
      'MAC address',
  'Máy tính tự gửi MAC mỗi lần kết nối. Chỉ cần nhập tay nếu cửa sổ HeDeck trên máy tính báo không đọc được. Xem bằng lệnh: getmac /v':
      'The PC sends its MAC every time it connects. Only type it in if the HeDeck window on the PC says it could not read it. To look it up: getmac /v',
  'Lưu':
      'Save',
  'MAC không hợp lệ — cần 12 chữ số hex':
      'Invalid MAC — needs 12 hex digits',
  'Đã lưu MAC {0}':
      'Saved MAC {0}',
  'Tự mở trang này khi…':
      'Open this page automatically when…',
  'Quét lại ứng dụng trên thiết bị':
      'Rescan apps on the device',
  'Thêm trang':
      'Add page',
  'Đổi tên trang này':
      'Rename this page',
  'Xoá trang này':
      'Delete this page',
  'Quên thiết bị này':
      'Forget this device',
  'Đang quét lại Start Menu…':
      'Rescanning the Start Menu…',
  'Tự đổi trang theo app đang dùng':
      'Switch pages to match the app in use',
  'Như Stream Deck: vào game là sang trang Game':
      'Like Stream Deck: open a game, jump to the Game page',
  'Tự mở trang "{0}" khi…':
      'Open page "{0}" automatically when…',
  'Deck chỉ đổi trang lúc bạn chuyển sang app khác trên thiết bị. Tự vuốt sang trang khác thì nó để yên.':
      'The deck only switches pages when you switch to another app on the device. Swipe to another page yourself and it stays put.',
  '…đang ở màn hình desktop':
      '…on the desktop',
  'Thu nhỏ hết cửa sổ hoặc Win+D. Chỉ một trang được chọn mục này.':
      'All windows minimized, or Win+D. Only one page can use this.',
  '…đang dùng một trong các app:':
      '…using one of these apps:',
  'Chưa chọn app nào':
      'No apps chosen',
  'App không còn trên thiết bị':
      'App no longer on the device',
  'Thêm app':
      'Add app',
  'Đang mở':
      'Open now',
  'Trang này không tự mở nữa':
      'This page no longer opens automatically',
  'Đã lưu — deck sẽ tự mở trang này':
      'Saved — the deck will open this page automatically',
  '{0} ô mỗi trang':
      '{0} tiles per page',
  'Bố cục lưới':
      'Grid layout',
  '5 × 2':
      '5 × 2',
  '5 × 3':
      '5 × 3',
  'Hề IT':
      'Hề IT',
  'Vân tay {0}':
      'Fingerprint {0}',
  'Tên trang':
      'Page name',
  'HeDeck trên máy tính là bản cũ — mở cửa sổ HeDeck trên máy tính, bấm "Xem và cập nhật"':
      'HeDeck on your PC is outdated — open the HeDeck window on the PC and click "Xem và cập nhật" (view and update)',
  'Máy tính chưa quét xong — xem cửa sổ HeDeck trên máy tính':
      'The PC has not finished scanning — check the HeDeck window on the PC',
  'Đang lấy danh sách ứng dụng…':
      'Getting the app list…',
  'Đang tìm thiết bị…':
      'Looking for the device…',
  'Chưa thấy thiết bị · thử lại sau {0}s':
      'Device not found · retrying in {0}s',
  'Đang thử lại…':
      'Retrying…',
  'Cần ghép cặp lại':
      'Needs pairing again',
  'Ngoại tuyến':
      'Offline',
  'Ghép cặp lại':
      'Pair again',
  'Thử kết nối lại ngay':
      'Reconnect now',
  'Hiệu năng: FPS, nhiệt độ':
      'Performance: FPS, temperatures',
  'Touchpad và bàn phím':
      'Touchpad & keyboard',
  'Nguồn máy tính':
      'Computer power',
  'Bật máy tính':
      'Turn on the computer',
  'Sửa bố cục':
      'Edit layout',
  'Tuỳ chọn':
      'Options',
  'Tuỳ chọn HeDeck':
      'HeDeck options',
  'Nhập địa chỉ IP hiện trên cửa sổ HeDeck ở máy tính':
      'Enter the IP address shown in the HeDeck window on your PC',
  'Mã ghép cặp gồm 6 chữ số':
      'The pairing code has 6 digits',
  'Điện thoại Android':
      'Android phone',
  'Không ghép cặp được. Kiểm tra IP và mã.':
      'Pairing failed. Check the IP and code.',
  'Kết nối tới thiết bị':
      'Connect to the device',
  'Mở HeDeck trên máy tính Windows, rồi nhập địa chỉ và mã 6 số hiện trên cửa sổ đó.':
      'Open HeDeck on your Windows PC, then enter the address and the 6-digit code shown in its window.',
  'Dùng máy ảo Android? Chạy adb reverse tcp:8787 tcp:8787 rồi nhập 127.0.0.1.':
      'Using an Android emulator? Run adb reverse tcp:8787 tcp:8787 then enter 127.0.0.1.',
  'Địa chỉ IP':
      'IP address',
  'Cổng':
      'Port',
  'Mã ghép cặp':
      'Pairing code',
  'Máy này chưa tạo được khoá điện thoại':
      'This phone could not create its key',
  'Khoá điện thoại {0}':
      'Phone key {0}',
  'Ghép cặp':
      'Pair',
  'Máy tìm thấy trong mạng':
      'Computers found on the network',
  'Quét lại':
      'Scan again',
  'Chưa thấy máy nào. Nhập IP thủ công ở dưới cũng được.':
      'No computers found yet. You can enter the IP manually below.',
  'Hiệu năng':
      'Performance',
  'Đang đo…':
      'Measuring…',
  'FPS 60 giây':
      'FPS, last 60 s',
  'Tải':
      'Load',
  'Công suất':
      'Power',
  'Tải CPU':
      'CPU load',
  'Nhiệt độ 60 giây':
      'Temperature, last 60 s',
  'Quạt':
      'Fan',
  'Tải GPU':
      'GPU load',
  'Đang dùng':
      'In use',
  'Mạng':
      'Network',
  'Tải xuống':
      'Download',
  'Tải lên':
      'Upload',
  'FPS cần RivaTuner Statistics Server (RTSS) — cài kèm MSI Afterburner. Mở RTSS trước khi vào game, FPS hiện sau vài giây.':
      'FPS needs RivaTuner Statistics Server (RTSS) — installed with MSI Afterburner. Start RTSS before launching the game; FPS shows up after a few seconds.',
  'Nhiệt độ, xung và công suất CPU cần LibreHardwareMonitor: chạy bằng quyền Administrator, vào Options → Remote Web Server → Run (cổng 8085).':
      'CPU temperature, clock and power need LibreHardwareMonitor: run it as Administrator, then Options → Remote Web Server → Run (port 8085).',
  'Không đọc được GPU. Card NVIDIA cần driver mới; card khác cần LibreHardwareMonitor như trên.':
      'Could not read the GPU. NVIDIA cards need a recent driver; other cards need LibreHardwareMonitor as above.',
  'Nóng':
      'Hot',
  'Ấm':
      'Warm',
  'Mát':
      'Cool',
  'thấp {0} · cao {1}':
      'low {0} · high {1}',
  'Tải {0} luồng':
      'Load on {0} threads',
  'hoạt ảnh xong':
      'animation done',
  'hết thời gian chờ':
      'timed out',
  'Chuyển cửa sổ':
      'Switch window',
  'Hiện desktop':
      'Show desktop',
  'Chụp màn hình':
      'Screenshot',
  'Bảng lệnh VS Code':
      'VS Code command palette',
  'Đóng cửa sổ':
      'Close window',
  'Hoàn tác':
      'Undo',
  'Chọn một ứng dụng trước đã':
      'Pick an app first',
  'Nhập ít nhất một tổ hợp phím cho mặt chính':
      'Enter at least one key combo for the front face',
  'Thêm ít nhất một ứng dụng cho chế độ này':
      'Add at least one app to this mode',
  'Ô hai trạng thái cần tổ hợp phím cho cả mặt phụ':
      'A two-state tile needs a key combo for the back face too',
  'Sửa ô': 'Edit tile',
  'Xoá ô': 'Delete tile',
  'Tên hiển thị · {0}': 'Label · {0}',
  'Tên hiển thị': 'Label',
  'Để trống thì hiện tên mặc định': 'Leave empty to show only the icon',
  'Âm lượng': 'Volume',
  'Chế độ': 'Mode',
  'Ô hai trạng thái': 'Two-state tile',
  'Bấm để bật, bấm lại để tắt. Mỗi mặt có icon và màu riêng.':
      'Tap to turn on, tap again to turn off. Each face has its own icon and color.',
  'Mặt chính':
      'Front face',
  'Mặt phụ':
      'Back face',
  'Tìm ứng dụng trên thiết bị':
      'Search apps on the device',
  'Quét lại Start Menu':
      'Rescan Start Menu',
  'Chọn từ cửa sổ đang mở trên PC':
      'Pick from windows open on the PC',
  'Chưa kết nối tới thiết bị nên không lấy được danh sách.':
      'Not connected to the device, so the list is unavailable.',
  'Đang lấy danh sách từ thiết bị…':
      'Getting the list from the device…',
  'Máy tính chưa gửi được danh sách ứng dụng. Bấm nút làm mới bên phải, hoặc xem cửa sổ HeDeck trên máy tính có báo lỗi không.':
      'The PC has not sent its app list yet. Tap refresh on the right, or check the HeDeck window on the PC for errors.',
  'Không có ứng dụng nào khớp.':
      'No matching apps.',
  'Ô này làm gì với âm lượng của app đó':
      'What this tile does to that app\'s volume',
  'Tăng 5%':
      'Up 5%',
  'Giảm 5%':
      'Down 5%',
  'Tổ hợp phím · {0}':
      'Key combo · {0}',
  'Tổ hợp phím':
      'Key combo',
  'Nhiều bước thì ngăn bằng dấu phẩy':
      'For several steps, separate them with commas',
  'Bấm ô là chạy lần lượt từ trên xuống. "Mở" bỏ qua app đã chạy sẵn, "Đóng" tắt hẳn app.':
      'Tapping the tile runs the steps top to bottom. "Open" skips apps already running, "Close" quits the app.',
  'Thêm ứng dụng':
      'Add app',
  'Từ cửa sổ đang mở':
      'From open windows',
  'Đóng':
      'Close',
  'Mở':
      'Open',
  'Bỏ bước này':
      'Remove this step',
  'Dùng icon mặc định':
      'Use default icon',
  'Chọn từ {0} icon':
      'Choose from {0} icons',
  'Màu nhấn':
      'Accent color',
  'Đang mở trên PC':
      'Open on the PC',
  'Mở app trên PC trước rồi chọn ở đây. App chưa có trong danh sách sẽ được thêm và giữ lại cả khi quét lại.':
      'Open the app on the PC first, then pick it here. Apps not in the list are added and kept after rescans.',
  'Không lấy được danh sách: {0}':
      'Could not get the list: {0}',
  'Không thấy cửa sổ nào đang mở':
      'No open windows found',
  '{0} cửa sổ · {1}':
      '{0} windows · {1}',
  'Đã có':
      'Added',
  'Không có ứng dụng nào':
      'No apps',
  'Tìm icon: micro, ghi hình, khoá…':
      'Search icons: mic, record, lock…',
  'Không tìm thấy icon nào':
      'No icons found',
  'Tốc độ con trỏ':
      'Pointer speed',
  'Ẩn bàn phím':
      'Hide keyboard',
  'Bàn phím':
      'Keyboard',
  'Đang giữ chuột trái — kéo rồi thả tay':
      'Holding left button — drag, then lift your finger',
  'Một ngón: di chuột · chạm để nhấp\nHai ngón: cuộn · chạm để nhấp phải\nGiữ yên một ngón rồi kéo: kéo thả':
      'One finger: move · tap to click\nTwo fingers: scroll · tap to right-click\nHold one finger still, then drag: drag and drop',
  'Trái':
      'Left',
  'Giữa':
      'Middle',
  'Phải':
      'Right',
  'Gõ ở đây, chữ hiện thẳng trên thiết bị':
      'Type here, the text appears directly on the device',
  'Màn hình thiết bị càng lớn thì nên để càng nhanh.':
      'The bigger the device\'s screen, the faster this should be.',
  'Đã thay bằng yêu cầu mới':
      'Replaced by a newer request',
  'Thiết bị không trả lời':
      'The device did not answer',
  'Lỗi không rõ':
      'Unknown error',
  'Máy tính từ chối kết nối — HeDeck trên máy tính đã mở chưa?':
      'The PC refused the connection — is HeDeck open on the PC?',
  'Máy tính chỉ nhận kết nối từ mạng nhà hoặc Tailscale':
      'The PC only accepts connections from your home network or Tailscale',
  'Hết thời gian chờ — kiểm tra Wi-Fi và tường lửa':
      'Timed out — check Wi-Fi and the firewall',
  'Không tới được máy — hai thiết bị có cùng Wi-Fi không?':
      'Cannot reach the computer — are both devices on the same Wi-Fi?',
  'Không kết nối được':
      'Could not connect',
  'Không tạo được khoá điện thoại':
      'Could not create the phone key',
  'Không tạo được khoá điện thoại: {0}':
      'Could not create the phone key: {0}',
  'không đọc được bộ nhớ máy ({0})':
      'could not read phone storage ({0})',
  'sinh khoá thất bại ({0})':
      'key generation failed ({0})',
  'không lưu được khoá xuống máy':
      'could not save the key to the phone',
  'không lưu được khoá ({0})':
      'could not save the key ({0})',
  'Chưa có khoá điện thoại':
      'No phone key yet',
  'Thêm ô':
      'Add tile',
  '{0} bước':
      '{0} steps',
  'Tắt sau {0}s':
      'Closing in {0}s',
  'Phát hoặc tạm dừng':
      'Play or pause',
  'máy tính':
      'computer',
  'mặt chính':
      'front face',
  'mặt phụ':
      'back face',
  'Tiếng Việt':
      'Tiếng Việt',
  'Ngôn ngữ':
      'Language',
  'Livestream':
      'Livestream',
  'Âm thanh':
      'Audio',
  'Cửa sổ':
      'Windows',
  'Hệ thống':
      'System',
  'Công việc':
      'Work',
  'Điều hướng':
      'Navigation',
  'Ký hiệu':
      'Symbols',
  'Chữ số':
      'Numbers',
  'Micro':
      'Mic',
  'Tắt micro':
      'Mic off',
  'Máy quay':
      'Camera',
  'Tắt máy quay':
      'Camera off',
  'Ghi hình':
      'Record',
  'Dừng ghi':
      'Stop recording',
  'Phát trực tiếp':
      'Go live',
  'Đổi cảnh':
      'Switch scene',
  'Camera trước':
      'Front camera',
  'Chia sẻ màn hình':
      'Share screen',
  'Tai nghe':
      'Headset',
  'Trò chuyện':
      'Chat',
  'Khách mời':
      'Guests',
  'Nổi bật':
      'Highlight',
  'Đánh dấu':
      'Mark',
  'Hẹn giờ':
      'Timer',
  'Tăng tiếng':
      'Volume up',
  'Giảm tiếng':
      'Volume down',
  'Phát':
      'Play',
  'Tạm dừng':
      'Pause',
  'Nhạc':
      'Music',
  'Cân bằng':
      'Equalizer',
  'Loa':
      'Speaker',
  'Đài':
      'Radio',
  'Danh sách phát':
      'Playlist',
  'Màn hình nền':
      'Desktop',
  'Thu nhỏ':
      'Minimize',
  'Phóng to':
      'Maximize',
  'Nhiều thẻ':
      'Tabs',
  'Chia đôi':
      'Split view',
  'Toàn màn hình':
      'Full screen',
  'Chuyển đổi':
      'Switch',
  'Nhiều lớp':
      'Layers',
  'Nguồn':
      'Power',
  'Cài đặt':
      'Settings',
  'Dòng lệnh':
      'Terminal',
  'Thư mục':
      'Folder',
  'Tìm kiếm':
      'Search',
  'Đồng bộ':
      'Sync',
  'Đám mây':
      'Cloud',
  'Wi-Fi':
      'Wi-Fi',
  'Bluetooth':
      'Bluetooth',
  'Pin':
      'Battery',
  'Độ sáng':
      'Brightness',
  'Lập trình':
      'Code',
  'Lỗi':
      'Bug',
  'Biên dịch':
      'Build',
  'Sao chép':
      'Copy',
  'Dán':
      'Paste',
  'Cắt':
      'Cut',
  'Làm lại':
      'Redo',
  'Thư':
      'Mail',
  'Lịch':
      'Calendar',
  'Ghi chú':
      'Notes',
  'Việc cần làm':
      'To-do',
  'Biểu đồ':
      'Chart',
  'In':
      'Print',
  'Vẽ':
      'Draw',
  'Hình ảnh':
      'Image',
  'Cắt clip':
      'Clip',
  'Lên':
      'Up',
  'Xuống':
      'Down',
  'Trang chủ':
      'Home',
  'Quay lại':
      'Back',
  'Tiến tới':
      'Forward',
  'Làm mới':
      'Refresh',
  'Mở mới':
      'Open new',
  'Liên kết':
      'Link',
  'Đánh dấu trang':
      'Bookmark',
  'Lịch sử':
      'History',
  'Tia chớp':
      'Lightning',
  'Lửa':
      'Fire',
  'Trái tim':
      'Heart',
  'Bóng đèn':
      'Light bulb',
  'Tên lửa':
      'Rocket',
  'Khiên':
      'Shield',
  'Chìa khoá':
      'Key',
  'Chuông':
      'Bell',
  'Tắt chuông':
      'Bell off',
  'Dấu tích':
      'Check',
  'Dấu nhân':
      'Cross',
  'Dấu cộng':
      'Plus',
  'Dấu trừ':
      'Minus',
  'Hình tròn':
      'Circle',
  'Hình vuông':
      'Square',
  'Tay cầm':
      'Gamepad',
  'Cà phê':
      'Coffee',
  'Mặt trăng':
      'Moon',
  'Mặt trời':
      'Sun',
  'Ghim':
      'Pin',
  'Số 1':
      'Number 1',
  'Số 2':
      'Number 2',
  'Số 3':
      'Number 3',
  'Số 4':
      'Number 4',
  'Số 5':
      'Number 5',
  'Số 6':
      'Number 6',
  'Số 7':
      'Number 7',
  'Số 8':
      'Number 8',
  'Số 9':
      'Number 9',
  'Kiểm tra cập nhật':
      'Check for updates',
  'Không hỏi được GitHub. Kiểm tra mạng Internet rồi thử lại.':
      'Could not reach GitHub. Check your Internet connection and try again.',
  'File tải về bị hỏng. Thử tải lại.':
      'The download is corrupted. Please download it again.',
  'Bản build này chưa có bộ cập nhật. Chạy lại setup_app.bat rồi build lại, hoặc tải APK trên trang GitHub.':
      'This build has no updater. Re-run setup_app.bat and build again, or download the APK from the GitHub page.',
  'Tải bản mới thất bại. Kiểm tra mạng rồi thử lại.':
      'Download failed. Check your network and try again.',
  'Không mở được trình cài đặt: {0}':
      'Could not open the installer: {0}',
  'Bản tự build trên máy':
      'Self-built version',
  'Đang dùng bản {0}':
      'Current version {0}',
  'Đang hỏi GitHub…':
      'Asking GitHub…',
  'Bạn đang dùng bản mới nhất.':
      'You are on the latest version.',
  'Có bản mới {0}':
      'Version {0} is available',
  'Bản đang dùng do bạn tự build, ký bằng khoá khác bản trên GitHub. Nếu Android báo "Chưa cài đặt ứng dụng", hãy gỡ HeDeck rồi cài lại — sẽ phải ghép cặp lại một lần.':
      'This copy was built on your own computer and signed with a different key than the GitHub version. If Android says "App not installed", uninstall HeDeck and install again — you will need to pair once more.',
  'Android sẽ hỏi xác nhận trước khi cài. Lần đầu cần cho phép HeDeck cài ứng dụng.':
      'Android will ask you to confirm before installing. The first time, allow HeDeck to install apps.',
  'Để sau':
      'Later',
  'Cập nhật':
      'Update',
  'Đang tải bản {0}… {1}%':
      'Downloading {0}… {1}%',
  'Đang tải bản {0}…':
      'Downloading {0}…',
  'Đã tải xong. Bấm "Cài đặt" trên màn hình của Android để hoàn tất. Nếu lỡ đóng, bấm "Mở lại trình cài đặt".':
      'Download complete. Tap "Install" on the Android screen to finish. If you closed it, tap "Open installer again".',
  'Mở lại trình cài đặt':
      'Open installer again',
  'Cập nhật HeDeck':
      'Update HeDeck',
  'Bản web luôn cùng phiên bản với HeDeck trên máy tính. Khi cửa sổ HeDeck trên máy tính báo có bản mới, bấm "Xem và cập nhật" ở đó rồi tải lại trang này.':
      'The web version always matches HeDeck on your PC. When the HeDeck window on the PC says a new version is out, click "Xem và cập nhật" (view and update) there, then reload this page.',
  'iPhone / iPad (web)':
      'iPhone / iPad (web)',
  'Android (web)':
      'Android (web)',
  'Trình duyệt web':
      'Web browser',
  'Quét mã QR trên cửa sổ HeDeck ở máy tính là ghép cặp luôn, khỏi phải gõ mã.':
      'Scan the QR code in the HeDeck window on your PC to pair instantly, no code to type.',
  'Từ xa':
      'Remote',
  'Đang nhờ trạm bật máy ở nhà…':
      'Asking the home wake station…',
  'Trạm ở nhà đã gửi tín hiệu bật máy. Windows cần khoảng 20–60 giây để lên.':
      'The home station sent the wake signal. Windows needs about 20–60 seconds to start.',
  'Không liên lạc được trạm bật máy — điện thoại deck ở nhà có còn nối Wi-Fi, bật Tailscale và hiện thông báo trạm không?':
      'Could not reach the wake station — is the deck phone at home on Wi-Fi, with Tailscale on and the station notification showing?',
  'Đã gửi tín hiệu trong mạng này, nhưng trạm ở nhà không trả lời. Nếu đang ở xa, máy sẽ không bật.':
      'Sent the signal on this network, but the home station did not answer. If you are away, the PC will not turn on.',
  'Trạm bật máy (điện thoại này để ở nhà)':
      'Wake station (this phone stays at home)',
  'Bật trên điện thoại deck luôn ở nhà, cắm sạc: điện thoại khác ở xa nhờ nó bật máy tính qua Tailscale':
      'Turn on for the deck phone that stays at home, plugged in: other phones away from home ask it to wake the PC over Tailscale',
  'Màn hình phụ':
      'Second screen',
  'Màn hình {0}':
      'Display {0}',
  'Hiện gì trên điện thoại?':
      'What should this phone show?',
  'Màn hình':
      'Displays',
  'màn hình chính':
      'main display',
  'màn hình ảo — kéo cửa sổ sang đây':
      'virtual display — drag windows onto it',
  'Cách điều khiển': 'How to control',
  'Chạm: nhấp · Kéo: cuộn · Giữ rồi thả: chuột phải · Giữ rồi kéo: kéo thả · Chụm: phóng to':
      'Tap: click · Drag: scroll · Hold and release: right-click · Hold and drag: drag · Pinch: zoom',
  'Không có cửa sổ nào đang mở':
      'No open windows',
  'Đổi màn hình / cửa sổ':
      'Switch display / window',
  'Bỏ phóng to':
      'Reset zoom',
  'Về deck':
      'Back to deck',
  'Cập nhật HeDeck trên máy tính để dùng màn hình phụ':
      'Update HeDeck on the PC to use the second screen',
  'Chưa kết nối máy tính':
      'Not connected to the PC',
  'Nguồn hình không còn':
      'The picture source is gone',
  'Màn hình này không còn nữa':
      'This display is no longer there',
  'Cửa sổ này đã đóng':
      'This window was closed',
  'Không mở được trình duyệt: {0}':
      'Could not open the browser: {0}',
  'Trình duyệt sẽ tải HeDeck.apk. Tải xong, bấm vào file để cài đè bản cũ — giữ nguyên ghép cặp và bố cục.':
      'Your browser will download HeDeck.apk. When it finishes, tap the file to install over the current version — pairing and layout are kept.',
  'Tải bản mới':
      'Download update',
  'Đã mở trình duyệt. Tải xong, bấm vào HeDeck.apk (trên thanh thông báo hoặc trong mục Tải xuống) rồi chọn "Cài đặt". Nếu Google Play Protect hỏi, chọn "Vẫn cài đặt".':
      'Browser opened. When the download finishes, tap HeDeck.apk (in the notification shade or Downloads) and choose "Install". If Google Play Protect asks, choose "Install anyway".',
  'Mở lại link tải':
      'Open the download link again',
  'Màn hình mở rộng':
      'Extended display',
  'Biến điện thoại thành màn hình thứ hai':
      'Turn this phone into a second display',
  'Windows nhận như màn hình thật: kéo chuột, kéo cửa sổ sang':
      'Windows sees a real display: move the mouse and drag windows onto it',
  'Cần cài driver trên máy tính một lần':
      'Needs a one-time driver install on the PC',
  'Windows đã có màn hình mới: kéo chuột hoặc cửa sổ sang bên phải. Đổi vị trí trong Settings → Display.':
      'Windows now has a new display: move the mouse or drag windows to the right. Rearrange it in Settings → Display.',
  'Không cắm được màn hình mở rộng':
      'Could not add the extended display',
  'Cài màn hình mở rộng':
      'Install extended display',
  'Máy tính chưa có driver màn hình ảo (cài một lần, driver của Parsec, đã ký số). Cài ngay? Trên máy tính sẽ hiện hộp hỏi quyền Administrator — bấm Yes.':
      'The PC has no virtual display driver yet (one-time install of the signed Parsec driver). Install now? The PC will ask for Administrator permission — click Yes.',
  'Cài trên máy tính':
      'Install on the PC',
  'Đang cắm màn hình mở rộng vào Windows…':
      'Adding the extended display to Windows…',
  'Trên máy tính: bấm Yes, chờ cửa sổ cài đặt báo xong (khoảng nửa phút), rồi bấm Thử lại.':
      'On the PC: click Yes and wait for the installer window to finish (about half a minute), then tap Try again.',
  'Chọn màn hình / cửa sổ khác':
      'Pick another display / window',
  'Windows chưa bật màn hình mới. Mở Settings → Display, chọn màn hình mới → Extend these displays':
      'Windows has not enabled the new display. Open Settings → Display, pick the new display → Extend these displays',
  'Không thấy màn hình mới trong Windows':
      'The new display does not show up in Windows',
  'Tuỳ chỉnh màn hình chờ':
      'Customize standby',
  'tải {0}%':
      'load {0}%',
  'Nhạc trên PC':
      'Music on the PC',
  'âm lượng {0}%':
      'volume {0}%',
  'Số lớn':
      'Big digits',
  'Kim + lịch':
      'Analog + calendar',
  'Ban đêm':
      'Night',
  'Đồng hồ + máy tính':
      'Clock + PC',
  'Màn hình chờ':
      'Standby',
  'Màu chữ':
      'Text colour',
  'Đồng hồ 24 giờ':
      '24-hour clock',
  'Hiện giây':
      'Show seconds',
  'Hiện ngày':
      'Show date',
  'Chế độ đêm':
      'Night mode',
  '22:00 – 6:00: chữ đỏ mờ, không chói':
      '22:00 – 6:00: dim red digits, easy on the eyes',
  'Tự vào màn hình chờ':
      'Enter standby automatically',
  'khi không chạm vào deck (điện thoại Android: khi đang sạc)':
      'when the deck is not touched (Android phones: while charging)',
  'Tắt':
      'Off',
  '{0} phút':
      '{0} min',
  'Chạm vào màn hình chờ để hiện nút quay lại và nút tuỳ chỉnh.':
      'Tap the standby screen to show the back and customize buttons.',
  'cập nhật mỗi giây':
      'updated every second',
  'Mượt':
      'Smooth',
  'Ổn':
      'OK',
  'Giật':
      'Choppy',
  '60 GIÂY':
      '60 SECONDS',
  'tải CPU':
      'CPU load',
  'XUNG':
      'CLOCK',
  'CÔNG SUẤT':
      'POWER',
  '{0} LUỒNG':
      '{0} THREADS',
  'tải GPU':
      'GPU load',
  'QUẠT':
      'FAN',
  '{0} / {1} GB đang dùng':
      '{0} / {1} GB in use',
  'MẠNG':
      'NETWORK',
  'TẢI XUỐNG':
      'DOWNLOAD',
  'TẢI LÊN':
      'UPLOAD',
  'HeDeck tải bản mới ngay trong app (đóng hộp thoại vẫn tải tiếp). Cài đè lên bản cũ, giữ nguyên ghép cặp và bố cục.':
      'HeDeck downloads the update inside the app (it keeps going if you close this box). It installs over the current version and keeps your pairing and layout.',
  'Đóng hộp thoại vẫn tải tiếp, xem tiến trình trên thanh thông báo.':
      'Closing this box does not stop the download — progress shows in the notification shade.',
  'Ẩn':
      'Hide',
  'Đã tải và kiểm tra xong bản {0}.':
      'Version {0} is downloaded and verified.',
  'Kéo thanh thông báo xuống, bấm "HeDeck {0}" rồi chọn "Cài đặt". Hoặc bấm nút bên dưới, chọn HeDeck-{0}.apk. Lần đầu Android có thể hỏi cho phép ứng dụng Tải xuống cài ứng dụng — bật lên rồi quay lại.':
      'Pull down the notification shade, tap "HeDeck {0}" and choose "Install". Or tap the button below and pick HeDeck-{0}.apk. The first time, Android may ask to allow the Downloads app to install apps — turn it on and come back.',
  'Mở mục Tải xuống':
      'Open Downloads',
  'Hiện các nút': 'Show buttons',
  'Thu gọn các nút': 'Hide buttons',
  'Hiện nút nhạc và âm lượng': 'Show music and volume controls',
  'Thu gọn vào góc': 'Tuck into the corner',
  'Đang chạy ngầm · Tailscale {0}':
      'Running in background · Tailscale {0}',
  'Đang chạy, nhưng điện thoại này chưa bật Tailscale — điện thoại ở xa chưa gọi tới được':
      'Running, but Tailscale is not on for this phone — phones away from home cannot reach it yet',
  'Ẩn màn hình máy tính':
      'Hide PC screen',
  'Hiện màn hình máy tính':
      'Show PC screen',
  'Chất lượng hình':
      'Picture quality',
  'Tự động (vừa ở nhà, tiết kiệm khi ở xa)':
      'Automatic (medium at home, data saver away)',
  'Tiết kiệm dữ liệu':
      'Data saver',
  'Vừa':
      'Medium',
  'Nét':
      'Sharp',
  'Cập nhật HeDeck trên máy tính để xem màn hình tại đây.':
      'Update HeDeck on your PC to see its screen here.',
  'Đang tải màn hình máy tính…':
      'Loading PC screen…',
  'HeDeck trên máy tính là bản cũ — hãy cập nhật':
      'HeDeck on your PC is outdated — please update it',
  'Phiên bản {0}':
      'Version {0}',
  'Bản tự build':
      'Self-built',
  'Máy tính đã tắt chế độ xem màn hình':
      'The PC has screen viewing turned off',
  'Máy tính đang tắt lệnh nguồn (khoá, ngủ, tắt máy)':
      'The PC has power commands (lock, sleep, shut down) turned off',
  'Máy tính đang tắt macro':
      'The PC has macros turned off',
  'Máy tính đang tắt điều khiển chuột và bàn phím':
      'The PC has mouse and keyboard control turned off',
  'Mã đã hết hạn. Bấm "Mã mới" trên cửa sổ HeDeck ở máy tính để lấy mã mới.':
      'The code has expired. Click "Mã mới" (new code) in the HeDeck window on your PC to get a new one.',
  'Nút bật máy cho iPhone':
      'iPhone wake button',
  '1. Bấm "Mở trang Bật PC" bên dưới (mở bằng Safari).\n2. Trong Safari: Chia sẻ → Thêm vào Màn hình chính → Thêm.\n3. Khi ở ngoài: bật Tailscale trên iPhone, chạm biểu tượng "Bật PC".\n\nTrang này do điện thoại deck ở nhà phục vụ nên dùng được cả khi máy tính đang tắt. Đường link chứa khoá bật máy — đừng gửi cho người khác.':
      '1. Tap "Open wake page" below (opens in Safari).\n2. In Safari: Share → Add to Home Screen → Add.\n3. When away: turn on Tailscale on the iPhone and tap the "Bật PC" icon.\n\nThe page is served by the deck phone at home, so it works even when the PC is off. The link contains the wake key — do not share it.',
  'Chưa có trạm bật máy. Trên điện thoại deck để ở nhà (app Android), cài Tailscale rồi vào ⚙ → bật "Trạm bật máy". Sau đó mở lại trang này khi máy tính đang bật.':
      'No wake station yet. On the deck phone that stays at home (Android app), install Tailscale, then go to ⚙ → turn on "Wake station". Then come back here while the PC is on.',
  'Đã chép đường link — dán vào Safari':
      'Link copied — paste it into Safari',
  'Chép link':
      'Copy link',
  'Mở trang Bật PC':
      'Open wake page',
  'Rất nét (tốn dữ liệu)':
      'Very sharp (uses more data)',
  'chụm hai ngón để thu nhỏ':
      'pinch to zoom out',
  'Trạm bật máy (điện thoại deck) đang không ở nhà nên không bật được máy.':
      'The wake station (deck phone) is not at home, so it cannot wake the PC.',
  'Bạn đang ở ngoài mạng nhà. Muốn bật máy từ xa cần một trạm bật máy để ở nhà (xem hướng dẫn Dùng từ xa).':
      'You are away from your home network. Waking the PC remotely needs a wake station that stays at home (see the remote-use guide).',
  // ---- ô mới, thư mục, bố cục mẫu, xuất/nhập, nhiều máy tính
  'Đã xoá ô':
      'Tile deleted',
  'Bố cục mẫu':
      'Starter layouts',
  'Xuất / nhập bố cục':
      'Export / import layout',
  'Máy tính khác':
      'Other PCs',
  'Máy tính khác ({0})':
      'Other PCs ({0})',
  'Đã xoá trang "{0}"':
      'Deleted page "{0}"',
  'Đã chuyển sang "{0}"':
      'Moved to "{0}"',
  'Trang "{0}" đã đầy':
      'Page "{0}" is full',
  'Giữ và kéo ô để đổi chỗ · thả lên chấm để sang trang':
      'Hold and drag to swap · drop on a dot to move page',
  'Quay lại {0}':
      'Back to {0}',
  'Nhập địa chỉ web, ví dụ youtube.com':
      'Enter a web address, e.g. youtube.com',
  'Nhập đoạn văn cần gõ':
      'Enter the text to type',
  'Chọn hoặc gõ tên cảnh trong OBS':
      'Pick or type an OBS scene name',
  'Chọn hoặc gõ tên nguồn trong OBS':
      'Pick or type an OBS source name',
  'Thời gian từ 1 đến 600 phút':
      'Time must be 1 to 600 minutes',
  'Chọn một lệnh plugin':
      'Pick a plugin action',
  'HeDeck trên máy tính là bản cũ, chưa chạy được loại ô này. Mở HeDeck trên máy tính → Cập nhật.':
      'HeDeck on the PC is too old for this tile type. Open HeDeck on the PC → Update.',
  'Lưu xong, chạm vào thư mục rồi bấm ✎ để thêm, sửa, sắp xếp các ô bên trong.':
      'After saving, tap the folder and press ✎ to add, edit and arrange the tiles inside.',
  'Thư mục chứa được cả một trang ô con. Lưu xong, chạm để mở rồi bấm ✎ để thêm ô.':
      'A folder holds a whole page of tiles. After saving, tap it and press ✎ to add tiles.',
  'Trang web':
      'Website',
  'Đoạn văn':
      'Snippet',
  'Số liệu':
      'Stats',
  'Các bước · {0}':
      'Steps · {0}',
  'Các bước':
      'Steps',
  'Mỗi dòng một bước: tổ hợp phím, wait:500 (chờ 0,5 giây), text:đoạn chữ':
      'One step per line: key combo, wait:500 (wait 0.5 s), text:some text',
  'Thêm bước chờ':
      'Add a wait',
  'Thêm bước gõ chữ':
      'Add typed text',
  'Đang ghi — gõ trên máy tính, Esc để dừng':
      'Recording — type on the PC, Esc to stop',
  'Ghi từ bàn phím máy tính':
      'Record from the PC keyboard',
  'Cần kết nối HeDeck bản mới trên máy tính':
      'Needs a connection to the latest HeDeck on the PC',
  'Chưa ghi được phím nào':
      'No keys were recorded',
  'Ô rộng (2 ô)':
      'Wide tile (2 slots)',
  'Chiếm cả ô bên phải — hợp với nhạc, đồng hồ, số liệu':
      'Takes the slot to its right — great for music, timers, stats',
  'Địa chỉ web':
      'Web address',
  'Mở bằng trình duyệt mặc định trên máy tính':
      'Opens in the PC\'s default browser',
  'Đoạn văn cần gõ':
      'Text to type',
  'Email, địa chỉ, câu trả lời mẫu…':
      'Email, address, canned reply…',
  'Gõ vào ô đang chọn trên máy tính, có dấu tiếng Việt':
      'Typed into the focused field on the PC, any language',
  'Bấm Enter sau khi gõ':
      'Press Enter afterwards',
  'Mỗi lần bấm chuyển sang thiết bị phát kế tiếp. Kết nối máy tính để chọn đúng loa và tai nghe muốn đổi qua lại.':
      'Each press switches to the next playback device. Connect to the PC to pick which speakers and headphones to cycle.',
  'Đổi vòng giữa (bỏ trống = tất cả):':
      'Cycle between (none ticked = all):',
  'Tên cảnh':
      'Scene name',
  'Tên nguồn âm thanh':
      'Audio source name',
  'Tên nguồn':
      'Source name',
  'Đang hỏi OBS…':
      'Asking OBS…',
  'Đã kết nối OBS · {0} cảnh':
      'Connected to OBS · {0} scenes',
  'Chưa kết nối OBS':
      'OBS not connected',
  'Thiết lập':
      'Settings',
  'Kết nối OBS':
      'Connect OBS',
  'Trong OBS: Tools → WebSocket Server Settings → bật Enable WebSocket server. Bấm Show Connect Info để xem mật khẩu.':
      'In OBS: Tools → WebSocket Server Settings → tick Enable WebSocket server. Click Show Connect Info to see the password.',
  'Máy chạy OBS':
      'OBS host',
  'Mật khẩu':
      'Password',
  'Để trống thì xoá mật khẩu đã lưu':
      'Leave empty to clear the saved password',
  'Số phút':
      'Minutes',
  'Hết giờ làm tự nghỉ 5 phút rồi vào lượt mới':
      'After each work block, a 5-minute break, then the next round',
  'Chạm ô: chạy / tạm dừng. Giữ ô lúc đang dừng: đặt lại. Đồng hồ chạy ngay trên điện thoại.':
      'Tap: start / pause. Hold while paused: reset. The timer runs on the phone.',
  'Nhiệt độ cần LibreHardwareMonitor, FPS cần RivaTuner chạy trên máy tính (xem màn hình Hiệu năng).':
      'Temperatures need LibreHardwareMonitor and FPS needs RivaTuner running on the PC (see the Performance screen).',
  'Kết nối HeDeck bản mới trên máy tính để xem các plugin.':
      'Connect to the latest HeDeck on the PC to see plugins.',
  'Không lấy được danh sách plugin: {0}':
      'Could not load plugins: {0}',
  'Máy tính chưa có plugin nào. Chép tệp .py vào thư mục .hedeck\\plugins trong thư mục người dùng (xem PLUGIN.md).':
      'The PC has no plugins yet. Copy a .py file into .hedeck\\plugins in your user folder (see PLUGIN.md).',
  'Đã nhận bố cục mới sửa trên máy tính':
      'Received the layout edited on the PC',
  'Mất kết nối tới máy tính':
      'Lost connection to the PC',
  '{0} ô':
      '{0} tiles',
  'Streamer':
      'Streamer',
  'OBS: phát, ghi, mic, cảnh · Discord · nhạc':
      'OBS: stream, record, mic · Discord · music',
  'Game thủ':
      'Gamer',
  'FPS, nhiệt độ · Steam, Discord · mic, tai nghe':
      'FPS, temps · Steam, Discord · mic, headset',
  'Văn phòng':
      'Office',
  'Trình duyệt, Office · Pomodoro · độ sáng, chế độ tối':
      'Browser, Office · Pomodoro · brightness, dark mode',
  'Dựng video':
      'Video editing',
  'Premiere, DaVinci, CapCut · cắt, hoàn tác, xuất':
      'Premiere, DaVinci, CapCut · cut, undo, export',
  'Stream':
      'Stream',
  'Mic':
      'Mic',
  'Loa / tai nghe':
      'Speakers / headset',
  'Game':
      'Game',
  'CPU':
      'CPU',
  'GPU':
      'GPU',
  'Ghi 30 giây cuối':
      'Record last 30 s',
  'Thêm':
      'More',
  'Tối hơn':
      'Dimmer',
  'Sáng hơn':
      'Brighter',
  'Sáng / tối':
      'Light / dark',
  'Phát / dừng':
      'Play / pause',
  'Xuất':
      'Export',
  'Giữ và kéo để đổi chỗ':
      'Hold and drag to swap',
  'Xong':
      'Done',
  'Sửa thư mục':
      'Edit folder',
  'Bắt đầu nhanh với bố cục mẫu':
      'Quick start with a starter layout',
  'Dựng sẵn một trang theo việc bạn hay làm. App nào máy tính không có thì bỏ qua. Sửa lại thoải mái sau đó.':
      'Builds a page for what you usually do. Apps the PC doesn\'t have are skipped. Edit freely afterwards.',
  'Để trống, tự dựng từ đầu':
      'Start empty, build my own',
  'Mẫu này chưa có ô nào dùng được trên máy tính này':
      'This layout has no tiles usable on this PC',
  'Đã thêm bố cục "{0}"':
      'Added the "{0}" layout',
  'Chia sẻ bố cục với bạn bè, hoặc cất một bản để dùng lại.':
      'Share a layout with friends, or keep a copy for later.',
  'Lưu vào máy tính':
      'Save to PC',
  'Tệp .hedeck trong thư mục Tài liệu\\HeDeck':
      'A .hedeck file in Documents\\HeDeck',
  'Mở từ máy tính':
      'Open from PC',
  'Chọn một tệp .hedeck đã lưu':
      'Pick a saved .hedeck file',
  'Chép bố cục':
      'Copy layout',
  'Dán vào tin nhắn để gửi cho người khác':
      'Paste it into a message to share',
  'Dán bố cục':
      'Paste layout',
  'Dùng bố cục người khác gửi':
      'Use a layout someone sent you',
  'Muốn sắp xếp bằng chuột? Trên máy tính, mở cửa sổ HeDeck → bấm "Sửa bố cục". Lưu xong điện thoại nhận ngay.':
      'Prefer a mouse? On the PC, open the HeDeck window → click "Edit layout". The phone gets it as soon as you save.',
  'Đây không phải bố cục HeDeck':
      'This is not a HeDeck layout',
  'Thay bố cục hiện tại?':
      'Replace the current layout?',
  'Bố cục mới có {0} trang. Bố cục đang dùng sẽ bị thay (chép ra trước nếu muốn giữ).':
      'The new layout has {0} pages. Your current layout will be replaced (copy it first to keep it).',
  'Thay':
      'Replace',
  'Đã nhập bố cục':
      'Layout imported',
  'Đã chép bố cục':
      'Layout copied',
  'Tên tệp':
      'File name',
  'Chưa có tệp .hedeck nào trong Tài liệu\\HeDeck':
      'No .hedeck files in Documents\\HeDeck yet',
  'Mở bố cục từ máy tính':
      'Open a layout from the PC',
  'Máy tính':
      'PCs',
  'Mỗi máy tính có bố cục riêng. Chạm để đổi máy.':
      'Each PC has its own layout. Tap to switch.',
  'Đang dùng · {0} trang':
      'In use · {0} pages',
  '{0} trang':
      '{0} pages',
  'Bỏ máy này':
      'Remove this PC',
  'Bỏ {0}?':
      'Remove {0}?',
  'Bố cục của máy này trên điện thoại sẽ mất. Muốn dùng lại phải ghép cặp lại.':
      'This PC\'s layout on the phone will be lost. You\'ll need to pair again to use it.',
  'Bỏ':
      'Remove',
  'Ghép thêm máy tính':
      'Pair another PC',
  'Máy đang dùng vẫn được giữ, đổi lại lúc nào cũng được':
      'The current PC is kept; switch back any time',
  'Hết giờ làm — nghỉ 5 phút nhé':
      'Work block done — take 5',
  'Hết giờ nghỉ — vào lượt mới':
      'Break over — next round',
  'Hết giờ!':
      'Time\'s up!',
  'Nhiệt độ CPU':
      'CPU temperature',
  'Nhiệt độ GPU':
      'GPU temperature',
  'Bật / tắt mic':
      'Mute / unmute mic',
  'Đổi loa ↔ tai nghe':
      'Switch speakers ↔ headset',
  'Tăng độ sáng màn hình':
      'Brightness up',
  'Giảm độ sáng màn hình':
      'Brightness down',
  'Chủ đề sáng / tối của Windows':
      'Windows light / dark theme',
  'Ẩn / hiện nguồn':
      'Show / hide source',
  'Tắt tiếng nguồn âm thanh':
      'Mute an audio source',
  'Bắt đầu / dừng phát':
      'Start / stop streaming',
  'Bắt đầu / dừng ghi':
      'Start / stop recording',
  'Mic đang tắt':
      'Mic muted',
  'Mic đang bật':
      'Mic live',
  'Độ sáng {0}%':
      'Brightness {0}%',
  'Đang tối':
      'Dark',
  'Đang sáng':
      'Light',
  'OBS chưa kết nối':
      'OBS not connected',
  'Nghỉ':
      'Break',
  'Làm · lượt {0}':
      'Work · round {0}',
  'Chạm để chạy lại':
      'Tap to restart',
  'Tạm dừng · giữ để đặt lại':
      'Paused · hold to reset',
  'Ô này cần HeDeck trên máy tính bản mới — mở HeDeck trên máy tính, bấm Cập nhật':
      'This tile needs the latest HeDeck on the PC — open HeDeck on the PC and click Update',
  'Chưa kết nối OBS — mở OBS, bật Tools → WebSocket Server Settings':
      'OBS not connected — open OBS and enable Tools → WebSocket Server Settings',
  'Đã tắt mic':
      'Mic muted',
  'Đã bật mic':
      'Mic unmuted',
  'Đã đổi thiết bị phát':
      'Playback device switched',
  'Đã chuyển chủ đề tối':
      'Switched to dark theme',
  'Đã chuyển chủ đề sáng':
      'Switched to light theme',
  'Thiết bị âm thanh này không còn cắm':
      'That audio device is no longer plugged in',
  'OBS trả lời lạ':
      'OBS sent an unexpected reply',
  'OBS cần mật khẩu WebSocket — nhập trong ô OBS':
      'OBS needs its WebSocket password — enter it in the OBS tile',
  'Sai mật khẩu WebSocket của OBS':
      'Wrong OBS WebSocket password',
  'OBS chưa mở, hoặc chưa bật WebSocket Server':
      'OBS isn\'t open, or its WebSocket Server is off',
  'OBS đã đóng':
      'OBS was closed',
  'OBS không trả lời':
      'OBS did not answer',
  'Không thấy nguồn này trong cảnh':
      'That source isn\'t in this scene',
  'Tổng thời gian chờ của macro quá 60 giây':
      'Total macro wait is over 60 seconds',
  'Macro rỗng':
      'Empty macro',
  'Chỉ mở được địa chỉ web (http/https)':
      'Only web addresses (http/https) can be opened',
  'Đoạn văn rỗng':
      'Empty snippet',
  'Bố cục không hợp lệ':
      'Invalid layout',
  'Bố cục quá lớn':
      'Layout too large',
  'Tệp bố cục hỏng':
      'Broken layout file',
  'Không thấy tệp bố cục này':
      'Layout file not found',
  'Đang phát qua {0}':
      'Now playing through {0}',
  'Màn hình không cho chỉnh độ sáng từ máy tính':
      'This monitor doesn\'t allow brightness control from the PC',
  'Không thấy micro nào trên máy tính':
      'No microphone found on the PC',
  'Không có thiết bị phát nào':
      'No playback devices',
  'OBS từ chối lệnh':
      'OBS refused the command',
  'Mất kết nối OBS':
      'Lost connection to OBS',
  'Windows không cho ghi bàn phím':
      'Windows doesn\'t allow keyboard recording',
  'Đã lưu ảnh':
      'Screenshot saved',
  'Không có plugin này trên máy tính':
      'This plugin isn\'t on the PC',
  'Chụp cả màn hình':
      'Capture full screen',
  'Plugin không có hành động này':
      'The plugin has no such action',
  'Đã lưu thiết lập OBS.':
      'OBS settings saved.',
  'Đang ghi macro — gõ trên bàn phím máy tính, bấm Esc để dừng.':
      'Recording macro — type on the PC keyboard, press Esc to stop.',
  'Đen tuyền': 'Pure black',
  'Xanh đêm': 'Midnight blue',
  'Tím mận': 'Plum',
  'Rừng đêm': 'Night forest',
  'Sáng': 'Light',
  'Kem ấm': 'Warm cream',
  'Đá xám': 'Slate',
  'Không mở được ảnh này': 'Couldn\'t open this image',
  'Chủ đề': 'Theme',
  'Ô': 'Tiles',
  'Hình nền trang "{0}"': 'Wallpaper for page "{0}"',
  'Độ mượt': 'Smoothness',
  'Theo chủ đề': 'From theme',
  'Nổi khối': 'Raised',
  'Phẳng': 'Flat',
  'Luôn hiện tên ứng dụng': 'Always show app names',
  'Tắt thì ô chỉ còn icon, trừ khi bạn tự đặt tên':
      'When off, tiles show only the icon unless you name them',
  'Đang mở…': 'Opening…',
  'Ảnh của bạn': 'Your photo',
  'Đổi ảnh khác': 'Change photo',
  'Làm dịu hình nền': 'Soften wallpaper',
  'Mọi trang đã dùng hình nền này': 'All pages now use this wallpaper',
  'Dùng cho mọi trang': 'Use on all pages',
  'Chạy 90/120 Hz nếu màn hình có': 'Use 90/120 Hz when available',
  'Vuốt và chuyển động mượt hơn, tốn pin hơn một chút. Màn hình chờ luôn chạy tốc độ thường.':
      'Smoother swipes and animations for a little more battery. The standby screen always uses the normal rate.',
  'Đã xin màn hình chạy {0} Hz': 'Requested {0} Hz',
  'Màn hình điện thoại này chỉ có 60 Hz': 'This phone\'s screen is 60 Hz only',
  'Chủ đề, màu, hình nền, kiểu ô': 'Theme, colors, wallpaper, tile style',
  'Dùng ảnh hoặc GIF của bạn': 'Use your own image or GIF',
  'Phủ kín cả ô': 'Fill the whole tile',
  'Tắt thì ảnh nằm giữa ô như icon':
      'When off, the image sits in the middle like an icon',
  'Cực quang': 'Aurora',
  'Hoàng hôn': 'Sunset',
  'Đại dương': 'Ocean',
  'Neon': 'Neon',
  'Rừng sâu': 'Deep forest',
  'Than hồng': 'Embers',
  'Kẹo ngọt': 'Candy',
  'Than chì': 'Graphite',
};
