import 'dart:js_interop';
import 'dart:typed_data';

/// Bản web: cất trong IndexedDB (xem web/index.html). Trình duyệt có thể xoá
/// lúc nào cũng được; thiếu thì app xin lại từ máy tính.
@JS('hedeckBlobGet')
external JSPromise<JSUint8Array?> _get(String id);

@JS('hedeckBlobPut')
external JSPromise<JSAny?> _put(String id, JSUint8Array data);

@JS('hedeckPickImage')
external JSPromise<JSUint8Array?> _pick(int maxSide, bool keepGif);

Future<Uint8List?> readBlob(String bucket, String key) async {
  try {
    return (await _get('$bucket/$key').toDart)?.toDart;
  } catch (_) {
    return null;
  }
}

Future<void> writeBlob(String bucket, String key, Uint8List data) async {
  try {
    await _put('$bucket/$key', data.toJS).toDart;
  } catch (_) {}
}

/// Trình duyệt tự lo dung lượng.
Future<void> pruneBlobs(String bucket, Set<String> keep, int max) async {}

Future<Uint8List?> pickImage(
        {required int maxSide, bool keepGif = false}) async =>
    (await _pick(maxSide, keepGif).toDart)?.toDart;
