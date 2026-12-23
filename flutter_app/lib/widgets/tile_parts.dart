import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Vòng đo hở ở đáy (số đo) hoặc vòng tròn kín (hẹn giờ).
class GaugePainter extends CustomPainter {
  final double value;
  final Color color, track;

  /// Vòng kín, bắt đầu từ 12 giờ. false: cung 270° như đồng hồ xe.
  final bool full;

  GaugePainter(
      {required this.value,
      required this.color,
      required this.track,
      this.full = false});

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final stroke = (side * 0.085).clamp(3.0, 12.0);
    final rect = Rect.fromCircle(
        center: size.center(Offset.zero), radius: (side - stroke) / 2);
    final start = full ? -math.pi / 2 : math.pi * 0.75;
    final sweep = full ? math.pi * 2 : math.pi * 1.5;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, start, sweep, false, paint..color = track);
    final v = value.clamp(0.0, 1.0);
    if (v <= 0.004) return;
    canvas.drawArc(rect, start, sweep * v, false, paint..color = color);
  }

  @override
  bool shouldRepaint(GaugePainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Đường nhỏ từ những số đo gần nhất, tô nhạt dần xuống dưới.
class SparkPainter extends CustomPainter {
  final List<double> values;
  final Color color;

  SparkPainter(this.values, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    var lo = values.reduce(math.min), hi = values.reduce(math.max);
    // Biến động vài đơn vị thì đừng phóng thành núi.
    final pad = math.max((10 - (hi - lo)) / 2, 1.0);
    lo -= pad;
    hi += pad;
    // Mới có vài số đo thì kéo dãn dần cho kín bề ngang.
    final dx = size.width / (math.max(values.length, 8) - 1);
    final x0 = size.width - dx * (values.length - 1);
    final line = Path();
    for (var i = 0; i < values.length; i++) {
      final x = x0 + dx * i;
      final y = size.height * (1 - (values[i] - lo) / (hi - lo));
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(x0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.30), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  /// Danh sách được thêm tại chỗ nên không so được với lần trước.
  @override
  bool shouldRepaint(SparkPainter old) => true;
}

/// Vài cột nhạc đứng yên: có chuyển động thì điện thoại phải vẽ liên tục, tốn
/// pin cả ngày chỉ vì một hình trang trí. Hình khác nhau theo tên bài.
class MusicBars extends StatelessWidget {
  final String seed;
  final Color color;
  final double height;

  const MusicBars(
      {super.key,
      required this.seed,
      required this.color,
      required this.height});

  @override
  Widget build(BuildContext context) {
    var h = 7;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0xFFFFFF;
    }
    return SizedBox(
      height: height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 6; i++)
            Container(
              width: 3.5,
              margin: const EdgeInsets.only(right: 3),
              height: height * (0.35 + 0.65 * ((h >> (i * 3)) & 7) / 7),
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(2)),
            ),
        ],
      ),
    );
  }
}
