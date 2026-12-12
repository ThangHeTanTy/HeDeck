// Kiểm tra các phần dễ vỡ mà không cần điện thoại hay máy tính thật:
// đọc gói khung hình agent gửi, thiết lập màn hình chờ, số phiên bản.
//
//     flutter test

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hedeck/services/deck_connection.dart';
import 'package:hedeck/services/store.dart';
import 'package:hedeck/services/updater.dart';

/// Phần đầu 25 byte như agent/screen.py: magic, cỡ ảnh, cỡ màn hình, con
/// trỏ, vùng cắt, loại con trỏ.
Uint8List header(String magic, int fw, int fh,
    {int sw = 1920, int sh = 1080, int cx = 10, int cy = -1}) {
  final d = ByteData(25);
  for (var i = 0; i < 4; i++) {
    d.setUint8(i, magic.codeUnitAt(i));
  }
  d
    ..setUint16(4, fw)
    ..setUint16(6, fh)
    ..setUint16(8, sw)
    ..setUint16(10, sh)
    ..setInt16(12, cx)
    ..setInt16(14, cy)
    ..setUint16(16, 0)
    ..setUint16(18, 0)
    ..setUint16(20, sw)
    ..setUint16(22, sh)
    ..setUint8(24, 2);
  return d.buffer.asUint8List();
}

void main() {
  group('gói khung hình', () {
    test('HDS2 chỉ phần đầu: màn hình không đổi', () {
      final p = ScreenPacket.parse(header('HDS2', 0, 0))!;
      expect(p.jpeg, isNull);
      expect(p.tiles, isNull);
      expect(p.meta.screenW, 1920);
      expect(p.meta.cursorY, -1);
      expect(p.meta.cursorKind, 2);
    });

    test('HDS2 kèm ảnh', () {
      final b = BytesBuilder()
        ..add(header('HDS2', 1280, 720))
        ..add([0xFF, 0xD8, 0xFF]);
      final p = ScreenPacket.parse(b.toBytes())!;
      expect(p.imageW, 1280);
      expect(p.jpeg, [0xFF, 0xD8, 0xFF]);
    });

    test('HDS3: đọc đúng từng mảnh', () {
      final b = BytesBuilder()..add(header('HDS3', 1280, 720));
      b.add((ByteData(2)..setUint16(0, 2)).buffer.asUint8List());
      for (final (x, y, data) in [
        (0, 0, [1, 2, 3]),
        (128, 256, [4, 5]),
      ]) {
        final h = ByteData(12)
          ..setUint16(0, x)
          ..setUint16(2, y)
          ..setUint16(4, 128)
          ..setUint16(6, 128)
          ..setUint32(8, data.length);
        b
          ..add(h.buffer.asUint8List())
          ..add(data);
      }
      final p = ScreenPacket.parse(b.toBytes())!;
      expect(p.tiles!.length, 2);
      expect(p.tiles![1].x, 128);
      expect(p.tiles![1].y, 256);
      expect(p.tiles![1].jpeg, [4, 5]);
    });

    test('gói hỏng (mảnh dài hơn gói) thì bỏ qua', () {
      final b = BytesBuilder()..add(header('HDS3', 1280, 720));
      b.add((ByteData(2)..setUint16(0, 1)).buffer.asUint8List());
      b.add((ByteData(12)..setUint32(8, 999)).buffer.asUint8List());
      expect(ScreenPacket.parse(b.toBytes()), isNull);
      expect(ScreenPacket.parse(Uint8List(5)), isNull);
    });
  });

  group('màn hình chờ', () {
    test('lưu rồi đọc lại giữ nguyên', () {
      const st = StandbySettings(
          style: 3, color: 4, h24: false, seconds: true, autoMinutes: 5);
      final back = StandbySettings.decode(st.encode());
      expect(back.style, 3);
      expect(back.color, 4);
      expect(back.h24, isFalse);
      expect(back.seconds, isTrue);
      expect(back.autoMinutes, 5);
    });

    test('dữ liệu lạ thì về mặc định, không sập', () {
      expect(StandbySettings.decode('không phải json').style, 0);
      expect(StandbySettings.decode('{"style": 99, "auto": 7}').style, 3);
      expect(StandbySettings.decode('{"auto": 7}').autoMinutes, 0);
      expect(StandbySettings.decode(null).night, isTrue);
    });
  });

  test('đọc số phiên bản', () {
    expect(Updater.parseVersion('v1.4.0'), [1, 4, 0]);
    expect(Updater.parseVersion('2.10.3'), [2, 10, 3]);
    expect(Updater.parseVersion('dev'), isNull);
  });
}
