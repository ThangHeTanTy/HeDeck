import 'dart:async';

import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart';

import 'platform/blob_store_io.dart'
    if (dart.library.js_interop) 'platform/blob_store_web.dart';

/// Ảnh người dùng tự chọn (icon cho ô, hình nền trang). Mỗi ảnh mang tên là mã
/// băm của nội dung; bố cục chỉ lưu tên đó.
///
/// Thứ tự tìm: bộ nhớ → máy này → máy tính (bản sao, xem agent/blobs.py).
/// Báo cho nơi nghe khi có ảnh vừa về hoặc vừa nối lại máy tính, để ô nào còn
/// thiếu ảnh thì thử lại.
class ImageStore extends ChangeNotifier {
  static const _bucket = 'images';
  static const _keepInMemory = 40;

  final _mem = <String, Uint8List>{};
  final Map<String, Future<Uint8List?>> _loading = {};

  /// Xin máy tính một ảnh. Null khi máy tính không có hoặc chưa kết nối.
  Future<Uint8List?> Function(String key)? fetch;

  static String keyOf(Uint8List bytes) => const DartSha256()
      .hashSync(bytes)
      .bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join()
      .substring(0, 32);

  static bool isKey(String key) => RegExp(r'^[0-9a-f]{32}$').hasMatch(key);

  Uint8List? peek(String key) => _mem[key];

  void _remember(String key, Uint8List bytes) {
    _mem.remove(key);
    _mem[key] = bytes;
    while (_mem.length > _keepInMemory) {
      _mem.remove(_mem.keys.first);
    }
  }

  Future<String> add(Uint8List bytes) async {
    final key = keyOf(bytes);
    _remember(key, bytes);
    await writeBlob(_bucket, key, bytes);
    return key;
  }

  Future<Uint8List?> load(String key) {
    final hit = _mem[key];
    if (hit != null) return SynchronousFuture(hit);
    if (!isKey(key)) return SynchronousFuture(null);
    return _loading[key] ??= _load(key).whenComplete(() {
      _loading.remove(key);
    });
  }

  Future<Uint8List?> _load(String key) async {
    var bytes = await readBlob(_bucket, key);
    if (bytes == null || bytes.isEmpty) {
      bytes = await fetch?.call(key);
      // Tên là mã băm: sai mã thì không nhận.
      if (bytes == null || bytes.isEmpty || keyOf(bytes) != key) return null;
      await writeBlob(_bucket, key, bytes);
    }
    _remember(key, bytes);
    return bytes;
  }

  /// Dọn ảnh không còn ô hay trang nào dùng, khi đã tích lại nhiều.
  Future<void> prune(Set<String> inUse) => pruneBlobs(_bucket, inUse, 200);

  /// Vừa nối được máy tính: ô nào thiếu ảnh thì thử lại.
  void retryMissing() => notifyListeners();
}
