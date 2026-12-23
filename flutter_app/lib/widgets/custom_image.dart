import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/deck_connection.dart';
import '../services/image_store.dart';
import 'app_icon.dart' show dominantColor;

/// Ảnh người dùng tự chọn, tìm theo mã trong ImageStore. Chưa có thì chừa
/// đúng chỗ ([missing]); nối lại máy tính sẽ tự thử tải lại.
class CustomImage extends StatefulWidget {
  final String imageKey;
  final double? width, height;
  final BoxFit fit;
  final Widget missing;

  const CustomImage(
    this.imageKey, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.missing = const SizedBox.shrink(),
  });

  static final Map<String, Color?> _colors = {};

  /// Màu chủ đạo của ảnh, để ô nhuộm theo. Chỉ giải mã bản 48 px.
  static Future<Color?> colorOf(String key, ImageStore store) async {
    if (_colors.containsKey(key)) return _colors[key];
    final bytes = await store.load(key);
    if (bytes == null) return null;
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 48);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return _colors[key] =
          data == null ? null : dominantColor(data.buffer.asUint8List());
    } catch (_) {
      return _colors[key] = null;
    }
  }

  static Color? peekColor(String key) => _colors[key];
  static bool knowsColor(String key) => _colors.containsKey(key);

  @override
  State<CustomImage> createState() => _CustomImageState();
}

class _CustomImageState extends State<CustomImage> {
  late final ImageStore _store = context.read<DeckConnection>().images;
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _store.addListener(_retry);
    _bytes = _store.peek(widget.imageKey);
    if (_bytes == null) _load();
  }

  @override
  void didUpdateWidget(CustomImage old) {
    super.didUpdateWidget(old);
    if (old.imageKey == widget.imageKey) return;
    _bytes = _store.peek(widget.imageKey);
    if (_bytes == null) _load();
  }

  @override
  void dispose() {
    _store.removeListener(_retry);
    super.dispose();
  }

  void _retry() {
    if (_bytes == null) _load();
  }

  Future<void> _load() async {
    final key = widget.imageKey;
    final bytes = await _store.load(key);
    if (mounted && bytes != null && key == widget.imageKey) {
      setState(() => _bytes = bytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) {
      return SizedBox(
          width: widget.width, height: widget.height, child: widget.missing);
    }
    return Image.memory(
      bytes,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => widget.missing,
    );
  }
}
