import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('hedeck/display');

/// Màn hình 90/120 Hz: xin Android chạy ở tốc độ cao nhất (cùng độ phân
/// giải). [high] false: để Android tự quyết, đỡ pin. Trả về số Hz đang xin, 0
/// nếu máy không có gì để chọn.
Future<double> setHighRefresh(bool high) async {
  if (kIsWeb) return 0;
  try {
    return await _channel.invokeMethod<double>('highRefresh', high) ?? 0;
  } catch (_) {
    return 0; // chạy test, hoặc app build cũ chưa có phần này
  }
}
