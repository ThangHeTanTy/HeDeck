import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../services/deck_connection.dart';
import '../services/live_tiles.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'custom_image.dart';
import 'icon_library.dart';
import 'tile_parts.dart';

class DeckTileView extends StatefulWidget {
  final DeckTile tile;
  final RemoteApp? app;
  final AppStatus status;
  final bool pending;
  final bool editing;

  /// Ô hai trạng thái đang ở mặt phụ.
  final bool flipped;

  /// Ô trống đầu tiên trong trang, chỗ duy nhất hiện dấu cộng.
  final bool isFirstEmpty;

  final VoidCallback onTap;
  final VoidCallback onEdit;

  /// Gọi khi giữ đủ 3 giây trên một ô đang chạy.
  final VoidCallback onForceClose;

  /// Chạm một ô số: chọn đúng cửa sổ đó, như ô xem trước trên taskbar.
  final void Function(RemoteWindow window)? onPickWindow;

  /// Giữ một ô số hoặc chạm "+N": mở danh sách đầy đủ các cửa sổ.
  final VoidCallback? onWindowList;

  /// Trạng thái thật (số đo, đồng hồ, mic đang tắt...). null: ô thường.
  final LiveFace? live;

  /// Giữ ô (ngoài lúc sửa bố cục) làm việc này thay vì mở màn hình sửa —
  /// ví dụ đặt lại đồng hồ hẹn giờ.
  final VoidCallback? onHold;

  final TileLook look;

  const DeckTileView({
    super.key,
    required this.tile,
    required this.status,
    required this.onTap,
    required this.onEdit,
    required this.onForceClose,
    this.app,
    this.pending = false,
    this.editing = false,
    this.flipped = false,
    this.isFirstEmpty = false,
    this.onPickWindow,
    this.onWindowList,
    this.live,
    this.onHold,
    this.look = const TileLook(),
  });

  /// Bo góc theo chiều cao ô: ô nhỏ (lưới 5×3) bo ít hơn cho cân.
  static double radiusFor(double height) => (height * 0.15).clamp(12.0, 22.0);

  @override
  State<DeckTileView> createState() => _DeckTileViewState();
}

class _DeckTileViewState extends State<DeckTileView>
    with SingleTickerProviderStateMixin {
  static const holdDuration = Duration(seconds: 3);
  static const _ease = Duration(milliseconds: 220);

  late final AnimationController _hold;
  final _down = ValueNotifier(false);
  Offset _downAt = Offset.zero;
  bool _closedByHold = false;

  /// Màu chủ đạo của icon app hoặc ảnh riêng, để nhuộm ô.
  Color? _imageColor;

  @override
  void initState() {
    super.initState();
    _hold = AnimationController(vsync: this, duration: holdDuration)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _fireClose();
      });
    _readImageColor();
  }

  @override
  void didUpdateWidget(DeckTileView old) {
    super.didUpdateWidget(old);
    if (old.app != widget.app ||
        old.tile != widget.tile ||
        old.flipped != widget.flipped) {
      _readImageColor();
    }
  }

  @override
  void dispose() {
    _hold.dispose();
    _down.dispose();
    super.dispose();
  }

  TileFace get _face => widget.tile.face(widget.flipped);

  /// Ảnh người dùng tự chọn cho mặt đang hiện.
  String? get _imageKey => imageKeyOf(_face.icon);

  /// Ảnh riêng phủ kín cả ô thay vì nằm giữa như icon.
  bool get _fillImage =>
      _imageKey != null && widget.tile.params['imgFill'] == true;

  /// Ô ứng dụng đang hiện icon thật của app.
  bool get _showsAppIcon =>
      widget.tile.kind == TileKind.app &&
      widget.app?.icon != null &&
      _imageKey == null &&
      IconLibrary.lookup(_face.icon) == null;

  /// Hỏi màu của ảnh đang hiện. Đã biết thì có ngay, chưa thì vẽ lại sau.
  void _readImageColor() {
    final custom = _imageKey;
    if (custom != null) {
      _imageColor = CustomImage.peekColor(custom);
      if (CustomImage.knowsColor(custom)) return;
      final store = context.read<DeckConnection>().images;
      CustomImage.colorOf(custom, store).then((c) {
        if (mounted && c != null && custom == _imageKey) {
          setState(() => _imageColor = c);
        }
      });
      return;
    }
    if (!_showsAppIcon) {
      _imageColor = null;
      return;
    }
    final app = widget.app!;
    _imageColor = AppIcon.peekColor(app.iconKey);
    if (AppIcon.knowsColor(app.iconKey)) return;
    AppIcon.colorOf(app.iconKey, app.icon!).then((c) {
      if (mounted && c != null && widget.app?.iconKey == app.iconKey) {
        setState(() => _imageColor = c);
      }
    });
  }

  /// Hàng số 1, 2, 3... chỉ hiện khi app có từ hai cửa sổ trở lên.
  /// Vẫn hiện cả lúc đang sửa bố cục (mờ đi, không bấm được), để không ai
  /// tưởng tính năng đánh số bị hỏng chỉ vì đang ở chế độ sửa.
  bool get _showWindows =>
      widget.tile.kind == TileKind.app &&
      widget.status.wins.length >= 2 &&
      widget.onPickWindow != null;

  /// Chỉ ô ứng dụng đang chạy mới cho giữ để tắt.
  bool get _canForceClose =>
      !widget.editing &&
      widget.tile.kind == TileKind.app &&
      widget.status.running;

  bool get _running =>
      widget.tile.kind == TileKind.app && widget.status.running;

  bool get _pending =>
      widget.tile.kind == TileKind.app && widget.pending && !_running;

  bool get _toggledOn => widget.tile.isToggle && widget.flipped;

  /// Ô đang "bật": viền sáng và toả nhẹ.
  bool get _lit =>
      _running || _pending || _toggledOn || (widget.live?.active ?? false);

  /// Màu của ô: nhuộm nền, viền và vệt toả sáng khi bật.
  Color get _tint {
    final live = widget.live;
    if (live != null && (live.active || live.color != null)) {
      return live.color ?? DeckColors.accent;
    }
    if (live?.dim ?? false) return DeckColors.muted;
    if (_pending) return DeckColors.accent;
    if (_showsAppIcon || _imageKey != null) {
      final c = _imageColor;
      return c == null ? DeckColors.muted : _readable(c);
    }
    return DeckColors.swatch(_face.accent);
  }

  /// Icon tối quá hoặc nhạt quá thì viền chìm vào nền: kéo độ sáng về vùng
  /// nhìn rõ trên chủ đề hiện tại, giữ nguyên sắc.
  static Color _readable(Color c) {
    final hsl = HSLColor.fromColor(c);
    final (lo, hi) = DeckColors.isDark ? (0.54, 0.74) : (0.32, 0.48);
    return hsl.withLightness(hsl.lightness.clamp(lo, hi)).toColor();
  }

  void _fireClose() {
    HapticFeedback.heavyImpact();
    _closedByHold = true;
    widget.onForceClose();
    _hold.reset();
    _down.value = false;
  }

  void _startHold() {
    if (!_canForceClose) return;
    _closedByHold = false;
    _hold.forward(from: 0);
  }

  void _cancelHold() {
    if (_hold.isAnimating) _hold.stop();
    _hold.reset();
  }

  void _handleTap() {
    // Vừa tắt app xong thì lần nhả tay này không tính là một cú chạm.
    if (_closedByHold) {
      _closedByHold = false;
      return;
    }
    widget.onTap();
  }

  // ------------------------------------------------------------------ nội dung

  /// Chữ dưới icon. Trạng thái đã do màu viền lo, nên chỉ còn tên tự đặt.
  String? get _caption {
    final tile = widget.tile;
    if (tile.isEmpty) return widget.isFirstEmpty ? t('Thêm ô') : null;
    final liveCaption = widget.live?.caption;
    if (liveCaption != null && liveCaption.isNotEmpty) return liveCaption;
    final label = _face.label;
    if (label.isNotEmpty) return label;
    // Macro không đặt tên thì hiện tổ hợp phím: icon giống nhau hết, không có
    // chữ thì chịu không phân biệt nổi.
    if (tile.kind == TileKind.macro && _face.keys.isNotEmpty) {
      return _face.keys.join(' › ');
    }
    if (tile.kind == TileKind.scene && tile.steps.isNotEmpty) {
      return t('{0} bước', [tile.steps.length]);
    }
    switch (tile.kind) {
      case TileKind.folder:
        return t('{0} ô', [tile.children.where((c) => !c.isEmpty).length]);
      case TileKind.url:
        final url = tile.param('url');
        return Uri.tryParse(url.contains('://') ? url : 'https://$url')?.host ??
            url;
      case TileKind.text:
        return tile.param('text').replaceAll('\n', ' ');
      case TileKind.system:
        return systemLabels[tile.param('action')];
      case TileKind.obs:
        final a = tile.param('action');
        if (a == 'scene') return tile.param('scene');
        if (a == 'mute') return tile.param('input');
        if (a == 'source') return tile.param('source');
        return obsLabels[a];
      case TileKind.plugin:
        return tile.param('action');
      case TileKind.app:
      case TileKind.appVolume:
        // Tên app: nhìn từ xa, hay hai app icon na ná nhau, vẫn biết ô nào.
        return widget.look.names || tile.kind == TileKind.appVolume
            ? widget.app?.name
            : null;
      default:
        return null;
    }
  }

  /// Tên hiện sáng, chữ gợi ý hiện mờ.
  bool get _captionIsName =>
      _face.label.isNotEmpty ||
      widget.tile.kind == TileKind.app ||
      (widget.live?.caption?.isNotEmpty ?? false);

  IconData get _glyph {
    // Icon người dùng chọn từ thư viện luôn được ưu tiên.
    final chosen = IconLibrary.lookup(_face.icon);
    if (chosen != null) return chosen;

    switch (widget.tile.kind) {
      case TileKind.app:
        return Icons.desktop_windows_rounded;
      case TileKind.macro:
        return Icons.keyboard_rounded;
      case TileKind.media:
        return _mediaGlyph(_face.mediaAction);
      case TileKind.appVolume:
        return switch (widget.tile.volumeAction) {
          'up' => Icons.volume_up_rounded,
          'down' => Icons.volume_down_rounded,
          _ => Icons.volume_off_rounded,
        };
      case TileKind.scene:
        return Icons.auto_awesome_rounded;
      case TileKind.folder:
        return Icons.folder_rounded;
      case TileKind.url:
        return Icons.public_rounded;
      case TileKind.text:
        return Icons.short_text_rounded;
      case TileKind.system:
        return switch (widget.tile.param('action')) {
          'audio_out' => Icons.headset_rounded,
          'brightness_up' => Icons.brightness_high_rounded,
          'brightness_down' => Icons.brightness_low_rounded,
          'dark_mode' => Icons.contrast_rounded,
          _ => Icons.mic_rounded,
        };
      case TileKind.obs:
        return switch (widget.tile.param('action')) {
          'stream' => Icons.sensors_rounded,
          'record' => Icons.fiber_manual_record_rounded,
          'mute' => Icons.mic_rounded,
          'source' => Icons.visibility_rounded,
          _ => Icons.movie_filter_rounded,
        };
      case TileKind.timer:
        return Icons.timer_rounded;
      case TileKind.stat:
        return Icons.thermostat_rounded;
      case TileKind.plugin:
        return Icons.extension_rounded;
      case TileKind.empty:
        return Icons.add_rounded;
    }
  }

  static IconData _mediaGlyph(String? action) => switch (action) {
        'next' => Icons.skip_next_rounded,
        'prev' => Icons.skip_previous_rounded,
        'volup' => Icons.volume_up_rounded,
        'voldown' => Icons.volume_down_rounded,
        'mute' => Icons.volume_off_rounded,
        'stop' => Icons.stop_rounded,
        _ => Icons.play_arrow_rounded,
      };

  // -------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    // Mỗi ô một lớp vẽ riêng: ô này đổi thì các ô khác không phải vẽ lại.
    return RepaintBoundary(
      child: LayoutBuilder(builder: (context, box) => _build(box.biggest)),
    );
  }

  double _pad(double room) => 6 + 4 * room;

  /// 0 với ô thấp (lưới 5×3), 1 với ô cao: ô thấp thì bớt khoảng trống để
  /// icon không quá bé.
  static double _room(double h) => ((h - 84) / 44).clamp(0.0, 1.0);

  /// Cạnh vùng vẽ icon khi chừa [top] phía trên.
  double _area(Size size, double top) {
    final room = _room(size.height);
    return math.max(
        18,
        math.min(
            size.width - 16, size.height - top - _pad(room) - _captionH(size)));
  }

  /// App không hiện tên vẫn cần chỗ cho chữ "Tắt sau 3s" lúc giữ, nhưng chỗ
  /// đó đè lên đáy ô, không tính vào đây.
  double _captionH(Size size) => _caption == null
      ? 0
      : _captionSize(size.height) * 1.25 + 2 + 3 * _room(size.height);

  static double _iconScale(double h) => 0.92 - 0.14 * _room(h);

  /// Xếp hàng số sao cho không đè lên icon: số cột, số hàng, và có phải đẩy
  /// icon xuống nhường chỗ không.
  (int, int, bool) _chipLayout(Size size) {
    final n = widget.status.wins.length;
    final room = _room(size.height);
    final icon = _area(size, _pad(room)) * _iconScale(size.height);
    final beside = _WindowChips.fit((size.width - icon) / 2 + 2);
    if (n <= beside) return (n, 1, false);
    // Ô thấp: đẩy icon xuống thì icon bé tí. Xếp số thành hai hàng bên cạnh.
    if (room < 0.5 && beside >= 2) return (beside, 2, false);
    return (math.max(1, _WindowChips.fit(size.width - 4)), 1, true);
  }

  Widget _build(Size size) {
    final (columns, rows, _) = _showWindows ? _chipLayout(size) : (0, 0, false);
    final body = Listener(
      // Nhún ngay lúc ngón tay chạm vào. onTapDown thì phải chờ 0,1 giây xem
      // có phải đang vuốt trang không, bấm nhanh là không thấy gì.
      onPointerDown: (e) {
        _downAt = e.position;
        if (!widget.tile.isEmpty) _down.value = true;
      },
      onPointerMove: (e) {
        if ((e.position - _downAt).distance > kTouchSlop) _down.value = false;
      },
      onPointerUp: (_) => _down.value = false,
      onPointerCancel: (_) => _down.value = false,
      child: GestureDetector(
        onTapDown: (_) => _startHold(),
        onTapUp: (_) => _cancelHold(),
        onTapCancel: _cancelHold,
        onTap: _handleTap,
        // Ô đang chạy dùng cú giữ để tắt, nên sửa ô phải qua nút bút chì.
        // Đang sửa bố cục thì cú giữ là để kéo ô đi (DeckGrid lo).
        onLongPress: widget.editing || _canForceClose
            ? null
            : (widget.onHold ?? widget.onEdit),
        child: _surface(size),
      ),
    );

    // Hàng số nằm ở lớp riêng phía trên, KHÔNG nằm trong vùng chạm của ô.
    // Nằm trong thì chạm một số cũng kích hoạt luôn đồng hồ giữ-để-tắt của
    // ô, viền đỏ chớp lên dù người dùng chỉ muốn chọn cửa sổ.
    return ValueListenableBuilder<bool>(
      valueListenable: _down,
      builder: (context, down, child) => AnimatedScale(
        scale: down ? 0.945 : 1,
        duration: Duration(milliseconds: down ? 70 : 260),
        curve: down ? Curves.easeOut : Curves.easeOutBack,
        child: child,
      ),
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          body,
          if (_showWindows)
            Positioned(
              right: 0,
              top: 0,
              child: IgnorePointer(
                // Đang sửa thì chạm ô nào cũng là mở màn hình sửa, kể cả chạm
                // trúng hàng số.
                ignoring: widget.editing,
                child: Opacity(
                  opacity: widget.editing ? 0.45 : 1,
                  child: _WindowChips(
                    windows: widget.status.wins,
                    columns: columns,
                    rows: rows,
                    onPick: (w) {
                      HapticFeedback.selectionClick();
                      widget.onPickWindow?.call(w);
                    },
                    onList: () {
                      HapticFeedback.mediumImpact();
                      widget.onWindowList?.call();
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Nền, viền, bóng của ô.
  (BoxDecoration, BoxDecoration) _decorations(double radius) {
    final look = widget.look;
    final dark = DeckColors.isDark;
    final tint = _tint;
    final lit = _lit;
    final round = BorderRadius.circular(radius);
    final glass = look.overWallpaper ? 0.74 : 1.0;

    if (widget.tile.isEmpty) {
      return (
        BoxDecoration(
          color: DeckColors.tileDim
              .withValues(alpha: look.overWallpaper ? 0.35 : 0.55),
          borderRadius: round,
        ),
        BoxDecoration(
          borderRadius: round,
          border: Border.all(
              color: DeckColors.line.withValues(alpha: 0.45), width: 1),
        ),
      );
    }

    final top = dark
        ? Color.lerp(DeckColors.tile, Colors.white, 0.035)!
        : DeckColors.tile;
    final bottom = look.flat
        ? DeckColors.tile
        : Color.lerp(DeckColors.tile, DeckColors.bg, dark ? 0.42 : 0.35)!;
    final (hi, lo) = look.flat
        ? (lit ? 0.16 : 0.0, lit ? 0.16 : 0.0)
        : dark
            ? (lit ? 0.30 : 0.20, lit ? 0.12 : 0.06)
            : (lit ? 0.22 : 0.13, lit ? 0.10 : 0.04);
    Color mix(Color base, double a) =>
        Color.alphaBlend(tint.withValues(alpha: a), base)
            .withValues(alpha: glass);

    return (
      BoxDecoration(
        borderRadius: round,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: const Alignment(0.6, 1),
          colors: [mix(look.flat ? bottom : top, hi), mix(bottom, lo)],
        ),
        boxShadow: look.flat
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.32 : 0.09),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
                BoxShadow(
                  color: tint.withValues(alpha: lit ? (dark ? 0.34 : 0.28) : 0),
                  blurRadius: 16,
                ),
              ],
      ),
      BoxDecoration(
        borderRadius: round,
        border: Border.all(
          color: lit
              ? tint.withValues(alpha: 0.8)
              : dark
                  ? Colors.white.withValues(alpha: 0.06)
                  : DeckColors.line,
          width: lit ? 1.4 : 1,
        ),
      ),
    );
  }

  Widget _surface(Size size) {
    final radius = DeckTileView.radiusFor(size.height);
    final (under, over) = _decorations(radius);
    final tile = widget.tile;

    return Stack(
      // expand: mọi lớp nhận đúng kích thước ô, không co theo nội dung.
      // Đây là điều kiện để icon căn giữa chuẩn ở cả hai chiều.
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: _ease,
          decoration: under,
          foregroundDecoration: over,
          child: _content(size, radius),
        ),

        // Sáng lên một chút lúc đang bấm.
        IgnorePointer(
          child: ValueListenableBuilder<bool>(
            valueListenable: _down,
            builder: (_, down, child) => AnimatedOpacity(
              opacity: down ? 1 : 0,
              duration: Duration(milliseconds: down ? 50 : 240),
              child: child,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: DeckColors.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(radius),
              ),
            ),
          ),
        ),

        // Viền đỏ chạy dần quanh ô khi đang giữ để tắt.
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _hold,
            builder: (_, __) => _hold.value <= 0
                ? const SizedBox.shrink()
                : CustomPaint(
                    painter: _HoldRingPainter(
                      progress: _hold.value,
                      color: DeckColors.danger,
                      radius: radius,
                    ),
                  ),
          ),
        ),

        if (_pending)
          Positioned(
            top: 10,
            right: 10,
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: DeckColors.accent),
          )
        else if (_running && !_showWindows)
          Positioned(top: 10, right: 11, child: _dot()),

        if (widget.editing && !tile.isEmpty)
          Positioned(
            top: 6,
            left: 6,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                  color: DeckColors.bg.withValues(alpha: 0.6),
                  shape: BoxShape.circle),
              child: Icon(Icons.edit_rounded, size: 12, color: DeckColors.text),
            ),
          ),
      ],
    );
  }

  /// App đang chạy với một cửa sổ (nhiều cửa sổ thì đã có hàng số).
  Widget _dot() => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: DeckColors.live,
          shape: BoxShape.circle,
          boxShadow: widget.look.flat
              ? null
              : [
                  BoxShadow(
                      color: DeckColors.live.withValues(alpha: 0.8),
                      blurRadius: 6)
                ],
        ),
      );

  Widget _content(Size size, double radius) {
    final tile = widget.tile;
    final live = widget.live;
    final wide = tile.span == 2 && size.width > size.height * 1.6;

    if (live?.title != null && wide) return _musicWide(size, radius);
    if (live?.image != null) {
      return _filled(
          size,
          radius,
          Image.memory(live!.image!,
              fit: BoxFit.cover,
              cacheWidth: _pixels(size.width),
              gaplessPlayback: true),
          badge: live.icon);
    }
    if (_fillImage && live?.big == null) {
      return _filled(size, radius, CustomImage(_imageKey!, fit: BoxFit.cover));
    }
    if (live?.big != null && live?.history != null && wide) {
      return _statWide(size);
    }
    return _standard(size);
  }

  int _pixels(double logical) =>
      (logical * (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1)).ceil();

  double _captionSize(double height) => (height * 0.105).clamp(11.0, 14.5);

  /// Dòng tên dưới icon; đang giữ để tắt thì thành đếm ngược.
  Widget _captionText(String? caption, double fontSize,
      {Color? color, TextAlign align = TextAlign.center}) {
    return AnimatedBuilder(
      animation: _hold,
      builder: (context, _) {
        final holding = _hold.value > 0;
        return Text(
          holding
              ? t('Tắt sau {0}s', [(3 - _hold.value * 3).ceil()])
              : caption ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: TextStyle(
            fontSize: fontSize,
            height: 1.25,
            fontWeight:
                holding || _captionIsName ? FontWeight.w600 : FontWeight.w400,
            color: holding
                ? (color == null ? DeckColors.danger : const Color(0xFFFF8A88))
                : color ??
                    (_captionIsName ? DeckColors.text : DeckColors.muted),
          ),
        );
      },
    );
  }

  /// Ô thường: icon (hoặc số đo) ở giữa, tên bên dưới.
  Widget _standard(Size size) {
    final h = size.height, w = size.width;
    final caption = _caption;
    final pad = _pad(_room(h));
    final font = _captionSize(h);
    final captionH = _captionH(size);
    final pushed = _showWindows && _chipLayout(size).$3;
    final top = pushed ? _WindowChips.rowHeight : pad;
    final area = _area(size, top);
    // Ô cao hơn rộng (màn hình dọc): đừng để tên trôi xa icon.
    final spare = math.max(0.0, (h - w * 1.1) / 2);

    final content = Padding(
      padding: EdgeInsets.fromLTRB(8, top + spare, 8, pad + spare),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              child: _icon(area, pushed ? 0.95 : _iconScale(h)),
            ),
          ),
          if (caption != null)
            SizedBox(
              height: captionH,
              child: Align(
                  alignment: Alignment.bottomCenter,
                  child: _captionText(caption, font)),
            ),
        ],
      ),
    );

    final progress = widget.live?.progress;
    if (progress == null && caption != null) return content;
    return Stack(
      fit: StackFit.expand,
      children: [
        content,
        if (caption == null)
          Positioned(
              left: 8, right: 8, bottom: 5, child: _captionText(null, font)),
        // Độ sáng màn hình: vạch mỏng ở đáy ô.
        if (progress != null)
          Positioned(
            left: 14,
            right: 14,
            bottom: 3,
            height: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                backgroundColor: DeckColors.line,
                color: _tint,
                minHeight: 3,
              ),
            ),
          ),
      ],
    );
  }

  Widget _icon(double area, double scale) {
    final tile = widget.tile;

    if (tile.isEmpty) {
      if (!widget.isFirstEmpty) return const SizedBox.shrink();
      return Icon(Icons.add_rounded,
          size: (area * 0.5).clamp(22.0, 44.0), color: DeckColors.muted);
    }

    final live = widget.live;
    if (live?.big != null) return _bigValue(area);

    final custom = _imageKey;
    if (custom != null && live?.icon == null) {
      final side = area * scale;
      return ClipRRect(
        borderRadius: BorderRadius.circular(side * 0.16),
        child: CustomImage(custom,
            width: side,
            height: side,
            missing: Icon(Icons.image_rounded,
                size: side * 0.7, color: DeckColors.muted)),
      );
    }

    final app = widget.app;
    if (_showsAppIcon && live?.icon == null) {
      return AppIcon(
        bytes: app!.icon!,
        cacheKey: app.iconKey,
        size: area * scale,
        nativePixels: app.iconNative,
      );
    }

    // Trạng thái thật đổi icon (mic → mic gạch...); không thì icon người dùng
    // chọn từ thư viện, rồi tới icon mặc định của loại ô.
    final glyph = live?.icon ?? _glyph;
    final dim = live?.dim ?? false;
    final color = dim
        ? DeckColors.muted
        : live != null && live.active
            ? (live.color ?? _tint)
            : _toggledOn
                ? _tint
                : DeckColors.swatch(_face.accent);
    return AnimatedSwitcher(
      duration: _ease,
      transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(
              scale: Tween(begin: 0.8, end: 1.0).animate(a), child: child)),
      child: Icon(
        glyph,
        key: ValueKey((glyph.codePoint, color.toARGB32())),
        size: (area * scale * 0.88).clamp(22.0, 120.0),
        color:
            DeckColors.isDark ? Color.lerp(color, Colors.white, 0.08) : color,
      ),
    );
  }

  /// Chữ số lớn, có hoặc không có vòng đo quanh.
  Widget _bigValue(double area) {
    final live = widget.live!;
    final gauge = live.gauge;
    final color = live.dim ? DeckColors.muted : (live.color ?? _tint);
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        live.big!,
        maxLines: 1,
        style: TextStyle(
          fontSize: gauge == null ? area * 0.5 : area * 0.31,
          height: 1.1,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: live.dim ? DeckColors.muted : DeckColors.text,
        ),
      ),
    );
    if (gauge != null) {
      return SizedBox.square(
        dimension: area,
        child: CustomPaint(
          painter: GaugePainter(
            value: gauge,
            color: color,
            track: DeckColors.text.withValues(alpha: 0.10),
            full: widget.tile.kind == TileKind.timer,
          ),
          child: Padding(
              padding: EdgeInsets.all(area * 0.17), child: Center(child: text)),
        ),
      );
    }
    final history = live.history;
    if (history == null || history.length < 2) return text;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: area * 0.56, child: text),
        SizedBox(
          height: area * 0.36,
          width: area * 1.5,
          child: CustomPaint(painter: SparkPainter(history, color)),
        ),
      ],
    );
  }

  /// Ô số đo rộng: vòng đo (hoặc con số) bên trái, biểu đồ gần đây bên phải.
  Widget _statWide(Size size) {
    final live = widget.live!;
    final pad = (size.height * 0.1).clamp(8.0, 14.0);
    final area = size.height - pad * 2;
    final color = live.dim ? DeckColors.muted : (live.color ?? _tint);
    return Padding(
      padding: EdgeInsets.all(pad),
      child: Row(
        children: [
          SizedBox(
            width: area,
            child: Center(
              child: live.gauge != null
                  ? _bigValue(area)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(live.big!,
                          style: TextStyle(
                              fontSize: area * 0.5,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              color: live.dim
                                  ? DeckColors.muted
                                  : DeckColors.text)),
                    ),
            ),
          ),
          SizedBox(width: pad),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _captionText(_caption, _captionSize(size.height),
                    align: TextAlign.left),
                const SizedBox(height: 6),
                Expanded(
                  child: CustomPaint(
                    painter: SparkPainter(live.history!, color),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Ảnh phủ kín ô (ảnh bìa, ảnh riêng), tên nằm trên dải tối ở đáy.
  Widget _filled(Size size, double radius, Widget image, {IconData? badge}) {
    final caption = _caption;
    final font = _captionSize(size.height);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          if (caption != null)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.45, 1],
                  colors: [Color(0x00000000), Color(0xD0000000)],
                ),
              ),
            ),
          Positioned(
            left: 9,
            right: 9,
            bottom: 7,
            child: _captionText(caption, font, color: Colors.white),
          ),
          if (badge != null)
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                    color: Color(0x8C000000), shape: BoxShape.circle),
                child: Icon(badge,
                    size: (size.height * 0.15).clamp(14.0, 22.0),
                    color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }

  /// Ô nhạc rộng: ảnh bìa bên trái, tên bài và ca sĩ bên phải, nền là chính
  /// ảnh bìa làm mờ.
  Widget _musicWide(Size size, double radius) {
    final live = widget.live!;
    final art = live.image;
    final h = size.height;
    final pad = (h * 0.1).clamp(7.0, 15.0);
    final cover = h - pad * 2;
    final compact = h < 104;
    final fg = art == null ? DeckColors.text : Colors.white;
    final title = _face.label.isNotEmpty ? _face.label : live.title!;

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (art != null) _BlurredArt(art),
          Padding(
            padding: EdgeInsets.all(pad),
            child: Row(
              children: [
                Container(
                  width: cover,
                  height: cover,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: DeckColors.tileDim,
                    borderRadius: BorderRadius.circular(radius * 0.65),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x55000000),
                          blurRadius: 12,
                          offset: Offset(0, 4))
                    ],
                  ),
                  child: art == null
                      ? Icon(Icons.music_note_rounded,
                          size: cover * 0.5, color: _tint)
                      : Image.memory(art,
                          fit: BoxFit.cover,
                          cacheWidth: _pixels(cover),
                          gaplessPlayback: true),
                ),
                SizedBox(width: pad),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: compact ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: fg,
                            fontSize: (h * 0.115).clamp(12.5, 18.0),
                            height: 1.2,
                            fontWeight: FontWeight.w700),
                      ),
                      if (live.subtitle?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 2),
                        Text(
                          live.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: fg.withValues(alpha: 0.78),
                              fontSize: (h * 0.095).clamp(11.0, 14.0)),
                        ),
                      ],
                      SizedBox(height: compact ? 5 : 10),
                      Row(
                        children: [
                          Icon(live.icon, size: compact ? 18 : 22, color: fg),
                          if (live.active) ...[
                            const SizedBox(width: 7),
                            MusicBars(
                                seed: live.title!,
                                color: fg.withValues(alpha: 0.9),
                                height: compact ? 13 : 17),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ảnh bìa làm mờ cho nền ô nhạc. Giải mã ảnh xuống còn vài chục điểm rồi
/// phóng to lên: nhìn như đã làm mờ mà không tốn bộ lọc nào của GPU.
class _BlurredArt extends StatelessWidget {
  final Uint8List art;
  const _BlurredArt(this.art);

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Transform.scale(
          scale: 1.15,
          child: Image.memory(art,
              cacheWidth: 14,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.high),
        ),
        const ColoredBox(color: Color(0x80000000)),
      ],
    );
  }
}

/// Các ô số 1, 2, 3... ở góc phải trên, mỗi số là một cửa sổ đang mở.
///
/// Chạm số: chọn cửa sổ đó (đang ở trước thì thu nhỏ). Giữ số, hoặc chạm
/// "+N" khi không đủ chỗ: mở danh sách đầy đủ kèm tên cửa sổ và nút đóng.
class _WindowChips extends StatelessWidget {
  static const _size = 20.0;
  static const _gap = 4.0;
  static const _edge = 7.0;

  /// Chiều cao một hàng kể cả lề trên. Vùng chạm rộng hơn hình vẽ, ngón tay
  /// to vẫn trúng.
  static const rowHeight = 30.0;

  /// Số ô vừa trong bề ngang [width] tính từ mép phải.
  static int fit(double width) =>
      math.max(0, ((width - _edge + _gap) / (_size + _gap)).floor());

  final List<RemoteWindow> windows;
  final int columns, rows;
  final void Function(RemoteWindow) onPick;
  final VoidCallback onList;

  const _WindowChips({
    required this.windows,
    required this.columns,
    required this.rows,
    required this.onPick,
    required this.onList,
  });

  @override
  Widget build(BuildContext context) {
    final fit = math.max(1, columns * rows);
    final overflow = windows.length > fit;
    final shown = overflow ? fit - 1 : windows.length;
    final count = overflow ? fit : windows.length;

    Widget chip(int i, int row, bool last) => overflow && i == shown
        ? _chip(
            label: '+${windows.length - shown}',
            active: false,
            last: last,
            first: row == 0,
            onTap: onList,
          )
        : _chip(
            label: '${i + 1}',
            active: windows[i].active,
            last: last,
            first: row == 0,
            onTap: () => onPick(windows[i]),
          );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var row = 0; row * columns < count; row++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = row * columns;
                  i < math.min(count, (row + 1) * columns);
                  i++)
                chip(i, row, i == math.min(count, (row + 1) * columns) - 1),
            ],
          ),
      ],
    );
  }

  Widget _chip({
    required String label,
    required bool active,
    required bool last,
    required bool first,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onList,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            0, first ? _edge : 0, last ? _edge : _gap, _gap),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: _size,
          height: _size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            // Cửa sổ đang ở trước trên thiết bị: tô đặc, nhìn là biết đang
            // ở đâu.
            color: active
                ? DeckColors.live
                : DeckColors.bg.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
                color: DeckColors.live.withValues(alpha: active ? 1 : 0.7)),
          ),
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 11.5,
              height: 1,
              fontWeight: FontWeight.w700,
              color: active ? DeckColors.bg : DeckColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Vẽ viền bo góc chạy dần từ 0 đến 100% theo tiến độ giữ.
class _HoldRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double radius;

  _HoldRingPainter({
    required this.progress,
    required this.color,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(1.25),
      Radius.circular(radius),
    );

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = color.withValues(alpha: 0.22);
    canvas.drawRRect(rrect, track);

    if (progress <= 0) return;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = color;

    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HoldRingPainter old) =>
      old.progress != progress || old.color != color;
}
