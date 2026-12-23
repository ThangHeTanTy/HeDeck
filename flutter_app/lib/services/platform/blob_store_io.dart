import 'dart:io';

import 'package:flutter/services.dart';

/// Kho tệp nhỏ trong vùng dữ liệu riêng của app (icon đã tải, ảnh người dùng
/// chọn). Không dùng plugin: MainActivity trả về thư mục và mở trình chọn ảnh.
const _channel = MethodChannel('hedeck/media');

Future<Directory>? _root;

Future<Directory> _findRoot() async {
  String? path;
  try {
    path = await _channel.invokeMethod<String>('filesDir');
  } catch (_) {
    // App build cũ hoặc lúc chạy test: dùng thư mục tạm, mất cũng tải lại được.
  }
  return Directory('${path ?? Directory.systemTemp.path}/hedeck');
}

Future<File> _file(String bucket, String key) async {
  final root = await (_root ??= _findRoot());
  final dir = Directory('${root.path}/$bucket');
  if (!await dir.exists()) await dir.create(recursive: true);
  return File('${dir.path}/$key');
}

Future<Uint8List?> readBlob(String bucket, String key) async {
  try {
    final f = await _file(bucket, key);
    return await f.exists() ? await f.readAsBytes() : null;
  } catch (_) {
    return null;
  }
}

Future<void> writeBlob(String bucket, String key, Uint8List data) async {
  try {
    final f = await _file(bucket, key);
    // Ghi ra tệp tạm rồi đổi tên: app bị tắt giữa chừng không để lại tệp cụt.
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(data, flush: true);
    await tmp.rename(f.path);
  } catch (_) {
    // Hết chỗ trống...: chỉ mất phần lưu sẵn, app vẫn chạy.
  }
}

/// Quá [max] tệp thì xoá những tệp không nằm trong [keep].
Future<void> pruneBlobs(String bucket, Set<String> keep, int max) async {
  try {
    final dir = (await _file(bucket, '_')).parent;
    final files = await dir.list().where((e) => e is File).toList();
    if (files.length <= max) return;
    for (final f in files) {
      if (!keep.contains(f.uri.pathSegments.last)) await f.delete();
    }
  } catch (_) {}
}

/// Mở trình chọn ảnh của Android. Ảnh lớn được thu nhỏ còn tối đa [maxSide];
/// ảnh động giữ nguyên nếu [keepGif]. Null: người dùng bỏ qua.
Future<Uint8List?> pickImage({required int maxSide, bool keepGif = false}) =>
    _channel.invokeMethod<Uint8List>(
        'pickImage', {'maxSide': maxSide, 'keepGif': keepGif});
