import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Icon đã dò xong vùng có nội dung thật.
class _Trimmed {
  final ui.Image image;

  /// Vùng thật sự có pixel không trong suốt, tính theo toạ độ ảnh gốc.
  final Rect content;

  _Trimmed(this.image, this.content);
}

/// Màu chủ đạo của một ảnh RGBA: màu nổi (đậm, tươi) chiếm nhiều chỗ nhất.
/// Null nếu ảnh gần như chỉ có trắng, đen, xám.
Color? dominantColor(Uint8List rgba) {
  const bins = 24;
  final weight = List.filled(bins, 0.0);
  final r = List.filled(bins, 0.0),
      g = List.filled(bins, 0.0),
      b = List.filled(bins, 0.0);
  var total = 0.0, seen = 0;
  // Lấy mẫu thưa: icon 256×256 chỉ cần vài nghìn điểm là đủ.
  final step = math.max(1, rgba.length ~/ 4 ~/ 6000) * 4;
  for (var i = 0; i + 3 < rgba.length; i += step) {
    if (rgba[i + 3] < 128) continue;
    seen++;
    final cr = rgba[i], cg = rgba[i + 1], cb = rgba[i + 2];
    final hi = math.max(cr, math.max(cg, cb));
    final lo = math.min(cr, math.min(cg, cb));
    final d = hi - lo;
    if (d < 24) continue; // xám
    final hue = hi == cr
        ? ((cg - cb) / d) % 6
        : hi == cg
            ? (cb - cr) / d + 2
            : (cr - cg) / d + 4;
    final bin = (hue / 6 * bins).floor() % bins;
    final w = d / hi * (hi / 255); // độ tươi × độ sáng
    weight[bin] += w;
    r[bin] += cr * w;
    g[bin] += cg * w;
    b[bin] += cb * w;
    total += w;
  }
  if (seen == 0 || total < seen * 0.03) return null;
  var best = 0;
  for (var i = 1; i < bins; i++) {
    if (weight[i] > weight[best]) best = i;
  }
  final w = weight[best];
  return Color.fromARGB(
      255, (r[best] / w).round(), (g[best] / w).round(), (b[best] / w).round());
}

/// Vẽ icon ứng dụng sao cho phần có nội dung luôn nằm giữa và lấp đầy ô.
///
/// Nhiều icon Windows là ảnh vuông nhưng hình vẽ chỉ chiếm một góc, phần còn
/// lại trong suốt. Vẽ thẳng ảnh đó ra thì icon trông nhỏ và lệch. Widget này
/// quét kênh alpha một lần để tìm vùng có nội dung, rồi chỉ vẽ đúng vùng đó.
class AppIcon extends StatefulWidget {
  final Uint8List bytes;

  /// Mã theo nội dung (RemoteApp.iconKey): icon giống nhau chỉ giải mã một
  /// lần, dù máy tính gửi lại danh sách bao nhiêu lần.
  final String cacheKey;

  /// Kích thước tối đa được phép chiếm.
  final double size;

  /// Độ phân giải gốc trên thiết bị. Khác 0 thì icon sẽ không bao giờ được vẽ
  /// lớn hơn số pixel thật nó có — thà nhỏ hơn một chút còn hơn vỡ hình.
  final int nativePixels;

  const AppIcon({
    super.key,
    required this.bytes,
    required this.size,
    this.cacheKey = '',
    this.nativePixels = 0,
  });

  /// Ảnh đã giải mã, dùng gần nhất nằm cuối. Mỗi icon 256×256 tốn 256 KB nên
  /// chỉ giữ chừng này; danh sách chọn app có thể lướt qua vài trăm icon.
  static const maxCached = 72;
  static final _cache = <String, Future<_Trimmed?>>{};

  /// Màu chủ đạo theo mã icon — nhỏ xíu nên giữ mãi.
  static final Map<String, Color?> _colors = {};

  @visibleForTesting
  static int get cachedCount => _cache.length;

  static String _keyFor(String cacheKey, Uint8List bytes) =>
      cacheKey.isNotEmpty ? cacheKey : 'h${Object.hashAll(bytes)}';

  static Future<_Trimmed?> _get(String key, Uint8List bytes) {
    final hit = _cache.remove(key);
    final future = hit ?? _decodeAndTrim(key, bytes);
    _cache[key] = future;
    while (_cache.length > maxCached) {
      final old = _cache.remove(_cache.keys.first)!;
      // Widget nào đang dùng thì giữ bản sao riêng (clone), bỏ bản gốc được.
      old.then((v) => v?.image.dispose());
    }
    return future;
  }

  /// Màu chủ đạo của icon, null nếu chưa biết hoặc icon không có màu.
  static Color? peekColor(String cacheKey) => _colors[cacheKey];

  static bool knowsColor(String cacheKey) => _colors.containsKey(cacheKey);

  static Future<Color?> colorOf(String cacheKey, Uint8List bytes) async {
    if (!_colors.containsKey(cacheKey)) await _get(cacheKey, bytes);
    return _colors[cacheKey];
  }

  static Future<_Trimmed?> _decodeAndTrim(String key, Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      final image = frame.image;

      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) {
        _colors[key] = null;
        return _Trimmed(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        );
      }

      final pixels = data.buffer.asUint8List();
      _colors[key] = dominantColor(pixels);
      final w = image.width, h = image.height;
      int minX = w, minY = h, maxX = -1, maxY = -1;

      for (var y = 0; y < h; y++) {
        final row = y * w * 4;
        for (var x = 0; x < w; x++) {
          // Ngưỡng 12 để bỏ qua viền khử răng cưa gần như trong suốt
          if (pixels[row + x * 4 + 3] > 12) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
          }
        }
      }

      final content = maxX < 0
          ? Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble())
          : Rect.fromLTRB(minX.toDouble(), minY.toDouble(),
              (maxX + 1).toDouble(), (maxY + 1).toDouble());

      return _Trimmed(image, content);
    } catch (_) {
      _colors[key] = null;
      return null;
    }
  }

  @override
  State<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<AppIcon> {
  _Trimmed? _ready;
  String _key = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AppIcon old) {
    super.didUpdateWidget(old);
    if (identical(old.bytes, widget.bytes) && old.cacheKey == widget.cacheKey) {
      return;
    }
    // Icon mới giống hệt icon cũ thì giữ nguyên, không chớp.
    if (AppIcon._keyFor(widget.cacheKey, widget.bytes) != _key) _load();
  }

  @override
  void dispose() {
    _ready?.image.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final key = _key = AppIcon._keyFor(widget.cacheKey, widget.bytes);
    final result = await AppIcon._get(key, widget.bytes);
    if (!mounted || key != _key) return;
    setState(() {
      _ready?.image.dispose();
      _ready = result == null
          ? null
          : _Trimmed(result.image.clone(), result.content);
    });
  }

  /// Số pixel thật mà vùng nội dung của icon có.
  double _availablePixels() {
    final ready = _ready;
    if (ready == null) return 0;
    var pixels = ready.content.shortestSide;
    if (widget.nativePixels > 0) {
      // Ảnh có thể đã được phóng to từ trước khi gửi sang, nên quy về tỉ lệ
      // vùng nội dung so với cả ảnh rồi mới nhân với độ phân giải gốc.
      final ratio = ready.content.shortestSide / ready.image.width;
      pixels = math.min(pixels, widget.nativePixels * ratio);
    }
    return pixels;
  }

  @override
  Widget build(BuildContext context) {
    final ready = _ready;
    if (ready == null) {
      // Chưa giải mã xong: giữ đúng chỗ để lưới không nhảy
      return SizedBox.square(dimension: widget.size);
    }
    // Icon luôn chiếm ít nhất 82% ô — nhỏ hơn nữa thì nhìn lọt thỏm.
    // Trong khoảng đó, nếu độ phân giải gốc quá thấp thì thu bớt một chút cho
    // đỡ vỡ, nhưng không bao giờ thu xuống mức lấy thước đo pixel làm chủ.
    const floor = 0.82;
    var drawSize = widget.size;

    final pixels = _availablePixels();
    if (pixels > 0) {
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
      // Cho phép phóng tới 2,4 lần số pixel thật. Ở mức này mắt thường gần như
      // không thấy răng cưa, vì icon đã được nội suy bậc cao lúc vẽ.
      final comfortable = pixels / dpr * 2.4;
      drawSize = math.max(comfortable, widget.size * floor);
      drawSize = math.min(drawSize, widget.size);
    }

    return SizedBox.square(
      dimension: widget.size,
      child: Center(
        child: SizedBox.square(
          dimension: drawSize,
          child: CustomPaint(painter: _TrimmedIconPainter(ready)),
        ),
      ),
    );
  }
}

class _TrimmedIconPainter extends CustomPainter {
  final _Trimmed icon;

  _TrimmedIconPainter(this.icon);

  @override
  void paint(Canvas canvas, Size size) {
    final src = icon.content;
    if (src.isEmpty) return;

    final dst = Offset.zero & size;
    final scale = math.min(dst.width / src.width, dst.height / src.height);
    final target = Rect.fromCenter(
      center: dst.center,
      width: src.width * scale,
      height: src.height * scale,
    );

    canvas.drawImageRect(
      icon.image,
      src,
      target,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_TrimmedIconPainter old) =>
      old.icon.image != icon.image || old.icon.content != icon.content;
}
