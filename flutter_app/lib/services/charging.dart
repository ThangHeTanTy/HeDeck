import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('hedeck/power');

/// Điện thoại đang cắm sạc không. Null: không biết (bản web, app build cũ) —
/// khi đó coi như được phép tự vào màn hình chờ.
Future<bool?> isCharging() async {
  if (kIsWeb) return null;
  try {
    return await _channel.invokeMethod<bool>('charging');
  } catch (_) {
    return null;
  }
}
