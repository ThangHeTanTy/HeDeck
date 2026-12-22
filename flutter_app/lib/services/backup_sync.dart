import 'dart:async';
import 'dart:convert';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import 'deck_connection.dart';
import 'store.dart';

/// Giữ bản sao bố cục (trang, ô, thiết lập) trên máy tính.
///
/// Sửa gì thì vài giây sau gửi bản mới lên agent. Vào được agent mà máy này
/// chưa có bố cục riêng (cài lại app, biểu tượng iPhone mới, iOS xoá dữ liệu
/// trang lâu không mở) thì lấy lại từ bản sao — khỏi dựng lại từ đầu.
void attachBackupSync(Store store, DeckConnection conn) {
  Timer? timer;
  var lastSent = '';

  void push() {
    if (!conn.isOnline || !store.hasOwnLayout) return;
    final data = store.backupData();
    final text = jsonEncode(data);
    if (text == lastSent) return;
    lastSent = text;
    conn.sendBackup(data);
    // Ảnh riêng mà bố cục vừa gửi đang dùng: máy tính thiếu thì gửi bù.
    conn.syncImages(imageKeysOf(store.pages));
  }

  store.addListener(() {
    timer?.cancel();
    timer = Timer(const Duration(seconds: 3), push);
  });

  conn.onAuthed = (backup, pcRev) async {
    if (backup != null && pcRev > store.pcRev) {
      // Đã sửa bố cục trên máy tính (trang Sửa bố cục) lúc điện thoại không
      // kết nối: bản trên máy tính mới hơn.
      await store.applyPcLayout(backup, pcRev);
      lastSent = jsonEncode(store.backupData());
    } else if (backup != null && !store.hasOwnLayout) {
      await store.restoreBackup(backup);
      lastSent = jsonEncode(store.backupData());
    } else {
      // Sửa lúc mất kết nối thì giờ mới gửi được.
      push();
    }
    conn.syncImages(imageKeysOf(store.pages));
  };

  conn.onLayoutPush = (data, rev) async {
    if (await store.applyPcLayout(data, rev)) {
      lastSent = jsonEncode(store.backupData());
      conn.toasts.add(t('Đã nhận bố cục mới sửa trên máy tính'));
    }
  };
}
