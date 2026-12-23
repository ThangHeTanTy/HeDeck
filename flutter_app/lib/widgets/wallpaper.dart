import 'package:flutter/material.dart';

import '../models/deck.dart';
import '../theme.dart';
import 'custom_image.dart';

/// Các hình nền dải màu có sẵn: (tên lưu, tên hiện, màu). Không phải ảnh nên
/// không tốn chỗ, nét ở mọi màn hình.
class Wallpapers {
  static const presets = <(String, String, List<Color>)>[
    (
      'aurora',
      'Cực quang',
      [
        Color(0xFF0B1026),
        Color(0xFF1B6E6A),
        Color(0xFF4B2F8F),
      ]
    ),
    (
      'sunset',
      'Hoàng hôn',
      [
        Color(0xFF2A1040),
        Color(0xFFB4376B),
        Color(0xFFF0904A),
      ]
    ),
    (
      'ocean',
      'Đại dương',
      [
        Color(0xFF041B33),
        Color(0xFF0B5C8E),
        Color(0xFF1FA39B),
      ]
    ),
    (
      'neon',
      'Neon',
      [
        Color(0xFF120327),
        Color(0xFF6A12B8),
        Color(0xFF0E7BD1),
      ]
    ),
    (
      'forest',
      'Rừng sâu',
      [
        Color(0xFF07170F),
        Color(0xFF1F5A34),
        Color(0xFF8A9A2F),
      ]
    ),
    (
      'ember',
      'Than hồng',
      [
        Color(0xFF14060A),
        Color(0xFF7A1B1B),
        Color(0xFFD4691E),
      ]
    ),
    (
      'candy',
      'Kẹo ngọt',
      [
        Color(0xFF6D4AAE),
        Color(0xFFD9689E),
        Color(0xFFF2B57F),
      ]
    ),
    (
      'graphite',
      'Than chì',
      [
        Color(0xFF0E0F12),
        Color(0xFF2C2F38),
        Color(0xFF494E5C),
      ]
    ),
  ];

  static List<Color>? colorsOf(String wallpaper) {
    if (!wallpaper.startsWith('g:')) return null;
    final name = wallpaper.substring(2);
    for (final p in presets) {
      if (p.$1 == name) return p.$3;
    }
    return null;
  }
}

/// Nền của deck: hình nền của trang, hoặc nền theo chủ đề với hai vệt sáng
/// nhẹ. Đứng yên hoàn toàn, chỉ vẽ lại lúc đổi trang.
class DeckBackground extends StatelessWidget {
  final String wallpaper;
  final int dim;

  const DeckBackground(
      {super.key, this.wallpaper = '', this.dim = DeckPage.defaultWallDim});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        // Ảnh cũ và mới chồng khít nhau, không co theo nội dung.
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, if (current != null) current],
        ),
        child: SizedBox.expand(
          key: ValueKey('$wallpaper/$dim'),
          child: _content(),
        ),
      ),
    );
  }

  Widget _content() {
    final p = DeckColors.palette;
    final image = imageKeyOf(wallpaper);
    final colors = Wallpapers.colorsOf(wallpaper);
    if (image == null && colors == null) {
      return CustomPaint(painter: _GlowPainter(p.bg, p.glowA, p.glowB));
    }
    // Làm tối theo màu nền của chủ đề, nên chủ đề sáng thì phủ sáng.
    final shade = p.bg.withValues(alpha: dim / 100);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(color: shade),
      child: colors != null
          ? CustomPaint(painter: _GradientPainter(colors))
          : ColoredBox(
              color: p.bg,
              child: CustomImage(image!, fit: BoxFit.cover),
            ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  final Color bg;
  final Color? a, b;
  _GlowPainter(this.bg, this.a, this.b);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = bg);
    void glow(Color? color, Alignment at, double radius) {
      if (color == null) return;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: at,
            radius: radius,
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(rect),
      );
    }

    // Tính theo cạnh ngắn của màn hình nên màn nào cũng chỉ sáng ở góc.
    glow(a, const Alignment(-0.7, -1.2), 1.15);
    glow(b, const Alignment(0.9, 1.25), 1.15);
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.bg != bg || old.a != a || old.b != b;
}

class _GradientPainter extends CustomPainter {
  final List<Color> colors;
  _GradientPainter(this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = colors[0]);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors[0], colors[1], colors[0]],
          stops: const [0.05, 0.6, 1],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.85, 0.9),
          radius: 1.5,
          colors: [colors[2], colors[2].withValues(alpha: 0)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GradientPainter old) => old.colors != colors;
}
