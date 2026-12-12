import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../services/live_tiles.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'icon_library.dart';

/// Trạng thái viền của một ô.
enum TileBorder {
  /// Chưa mở — không viền, ô chìm vào nền.
  idle,

  /// Vừa bấm mở, đang chờ cửa sổ xuất hiện — viền tím.
  pending,

  /// Đang chạy — viền xanh lục.
  live,
}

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

  /// Gọi khi giữ đủ 5 giây trên một ô đang chạy.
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
  });

  @override
  State<DeckTileView> createState() => _DeckTileViewState();
}

class _DeckTileViewState extends State<DeckTileView>
    with SingleTickerProviderStateMixin {
  static const holdDuration = Duration(seconds: 3);

  late final AnimationController _hold;
  bool _down = false;
  bool _closedByHold = false;

  @override
  void initState() {
    super.initState();
    _hold = AnimationController(vsync: this, duration: holdDuration)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _fireClose();
      });
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  TileFace get _face => widget.tile.face(widget.flipped);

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

  TileBorder get _borderState {
    if (widget.tile.kind != TileKind.app) return TileBorder.idle;
    if (widget.status.running) return TileBorder.live;
    if (widget.pending) return TileBorder.pending;
    return TileBorder.idle;
  }

  void _fireClose() {
    HapticFeedback.heavyImpact();
    _closedByHold = true;
    widget.onForceClose();
    _hold.reset();
    if (mounted) setState(() => _down = false);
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
      default:
        return null;
    }
  }

  /// Tên tự đặt hiện sáng, chữ gợi ý hiện mờ.
  bool get _captionIsName =>
      _face.label.isNotEmpty || (widget.live?.caption?.isNotEmpty ?? false);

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
    final tile = widget.tile;
    final caption = _caption;

    final body = GestureDetector(
      onTapDown: (_) {
        setState(() => _down = true);
        _startHold();
      },
      onTapUp: (_) {
        setState(() => _down = false);
        _cancelHold();
      },
      onTapCancel: () {
        setState(() => _down = false);
        _cancelHold();
      },
      onTap: _handleTap,
      // Ô đang chạy dùng cú giữ để tắt, nên sửa ô phải qua nút bút chì.
      // Đang sửa bố cục thì cú giữ là để kéo ô đi (DeckGrid lo).
      onLongPress: widget.editing || _canForceClose
          ? null
          : (widget.onHold ?? widget.onEdit),
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 90),
        child: AnimatedBuilder(
          animation: _hold,
          builder: (context, _) => _surface(tile, caption),
        ),
      ),
    );

    if (!_showWindows) return body;

    // Hàng số nằm ở lớp riêng phía trên, KHÔNG nằm trong vùng chạm của ô.
    // Nằm trong thì chạm một số cũng kích hoạt luôn đồng hồ giữ-để-tắt của
    // ô, viền đỏ chớp lên dù người dùng chỉ muốn chọn cửa sổ.
    return Stack(
      fit: StackFit.expand,
      children: [
        body,
        Positioned(
          left: 5,
          right: 5,
          top: 5,
          height: _WindowChips.height,
          child: IgnorePointer(
            // Đang sửa thì chạm ô nào cũng là mở màn hình sửa, kể cả chạm
            // trúng hàng số.
            ignoring: widget.editing,
            child: Opacity(
              opacity: widget.editing ? 0.45 : 1,
              child: _WindowChips(
                windows: widget.status.wins,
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
    );
  }

  Widget _surface(DeckTile tile, String? caption) {
    final holding = _hold.value > 0;
    final state = _borderState;
    final showCaption = caption != null || holding;

    final live = widget.live;
    final liveOn = live != null && live.active;
    final liveColor = live?.color ?? DeckColors.accent;
    final baseBorder = liveOn
        ? liveColor
        : switch (state) {
            TileBorder.live => DeckColors.live,
            TileBorder.pending => DeckColors.accent,
            TileBorder.idle => widget.tile.isToggle && widget.flipped
                // Ô hai trạng thái đang bật: viền theo màu mặt phụ.
                ? DeckColors.swatch(widget.tile.back.accent)
                : Colors.transparent,
          };
    final borderWidth = (!liveOn &&
            state == TileBorder.idle &&
            !(widget.tile.isToggle && widget.flipped))
        ? 0.0
        : 2.5;

    return Stack(
      // expand: mọi lớp nhận đúng kích thước ô, không co theo nội dung.
      // Đây là điều kiện để icon căn giữa chuẩn ở cả hai chiều.
      fit: StackFit.expand,
      children: [
        Container(
          decoration: BoxDecoration(
            color: tile.isEmpty
                ? DeckColors.tileDim
                : liveOn
                    ? Color.alphaBlend(
                        liveColor.withValues(alpha: 0.14), DeckColors.tile)
                : (widget.tile.isToggle && widget.flipped
                    // Nền sáng hơn một chút khi đang bật, thấy ngay từ xa.
                    ? Color.alphaBlend(
                        DeckColors.swatch(widget.tile.back.accent)
                            .withValues(alpha: 0.16),
                        DeckColors.tile)
                    : DeckColors.tile),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: holding ? Colors.transparent : baseBorder,
              width: holding ? 0 : borderWidth,
            ),
          ),
          // Lề mỏng nhất có thể để icon chiếm tối đa diện tích
          padding: EdgeInsets.fromLTRB(
              3,
              // Chừa chỗ cho hàng số phía trên icon.
              _showWindows ? _WindowChips.height + 8 : 3,
              3,
              showCaption ? 4 : 3),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    // Cạnh lớn nhất vẽ vừa cả bề ngang lẫn bề dọc còn lại
                    final side = math.min(box.maxWidth, box.maxHeight);
                    return Align(
                      alignment: Alignment.center,
                      child: _icon(side.clamp(20.0, 320.0)),
                    );
                  },
                ),
              ),
              if (showCaption) ...[
                const SizedBox(height: 2),
                SizedBox(
                  height: 14,
                  child: Text(
                    holding
                        ? t('Tắt sau {0}s', [(3 - _hold.value * 3).ceil()])
                        : caption!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.15,
                      fontWeight: holding
                          ? FontWeight.w600
                          : (_captionIsName
                              ? FontWeight.w500
                              : FontWeight.w400),
                      color: holding
                          ? DeckColors.danger
                          : (_captionIsName
                              ? DeckColors.text
                              : DeckColors.muted),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Tiến độ hẹn giờ / độ sáng: vạch mỏng ở đáy ô.
        if (live?.progress != null)
          Positioned(
            left: 10,
            right: 10,
            bottom: 3,
            height: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: live!.progress!.clamp(0.0, 1.0),
                backgroundColor: DeckColors.line,
                color: liveColor,
                minHeight: 3,
              ),
            ),
          ),

        // Viền đỏ chạy dần quanh ô khi đang giữ để tắt.
        if (holding)
          IgnorePointer(
            child: CustomPaint(
              painter: _HoldRingPainter(
                progress: _hold.value,
                color: DeckColors.danger,
                radius: 14,
              ),
            ),
          ),

        if (widget.editing && !tile.isEmpty)
          Positioned(
            top: 5,
            right: 5,
            child: Icon(Icons.edit_rounded, size: 14, color: DeckColors.muted),
          ),
      ],
    );
  }

  Widget _icon(double box) {
    final tile = widget.tile;

    if (tile.isEmpty) {
      if (!widget.isFirstEmpty) return const SizedBox.shrink();
      return Icon(Icons.add_rounded,
          size: box.clamp(24.0, 56.0), color: DeckColors.muted);
    }

    final live = widget.live;
    final dim = live?.dim ?? false;
    final tint = dim ? DeckColors.muted : DeckColors.swatch(_face.accent);

    // Ảnh bìa bài đang phát: phủ vuông giữa ô, kèm dấu phát/dừng nhỏ.
    final art = live?.image;
    if (art != null) {
      return SizedBox(
        width: box,
        height: box,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(art,
                  fit: BoxFit.cover, gaplessPlayback: true),
            ),
            if (live?.icon != null)
              Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  margin: const EdgeInsets.all(4),
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20)),
                  child: Icon(live!.icon,
                      size: (box * 0.22).clamp(12.0, 26.0),
                      color: Colors.white),
                ),
              ),
          ],
        ),
      );
    }

    // Số đo / đồng hồ: chữ lớn co theo ô.
    final big = live?.big;
    if (big != null) {
      return SizedBox(
        width: box * 1.6,
        height: box * 0.8,
        child: FittedBox(
          fit: BoxFit.contain,
          child: Text(
            big,
            maxLines: 1,
            style: TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: dim ? DeckColors.muted : (live?.color ?? tint),
            ),
          ),
        ),
      );
    }

    // Trạng thái thật đổi icon (mic → mic gạch...).
    if (live?.icon != null) {
      return Icon(live!.icon,
          size: box.clamp(24.0, 140.0),
          color: live.active ? (live.color ?? tint) : tint);
    }

    // Chọn icon từ thư viện thì dùng icon đó, kể cả với ô ứng dụng.
    final chosen = IconLibrary.lookup(_face.icon);
    if (chosen != null) {
      return Icon(chosen,
          size: box.clamp(24.0, 140.0), color: DeckColors.swatch(_face.accent));
    }

    final bytes = widget.app?.icon;
    if (tile.kind == TileKind.app && bytes != null) {
      return AppIcon(
        bytes: bytes,
        size: box,
        nativePixels: widget.app?.iconNative ?? 0,
      );
    }

    return Icon(
      _glyph,
      size: box.clamp(24.0, 140.0),
      color: tint,
    );
  }
}

/// Hàng ô số 1, 2, 3... phía trên icon, mỗi số là một cửa sổ đang mở.
///
/// Chạm số: chọn cửa sổ đó (đang ở trước thì thu nhỏ). Giữ số, hoặc chạm
/// "+N" khi không đủ chỗ: mở danh sách đầy đủ kèm tên cửa sổ và nút đóng.
class _WindowChips extends StatelessWidget {
  static const height = 18.0;
  static const _gap = 3.0;

  final List<RemoteWindow> windows;
  final void Function(RemoteWindow) onPick;
  final VoidCallback onList;

  const _WindowChips({
    required this.windows,
    required this.onPick,
    required this.onList,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final fit = ((box.maxWidth + _gap) / (height + _gap)).floor();
      final overflow = windows.length > fit;
      final shown = overflow ? math.max(fit - 1, 0) : windows.length;

      final chips = <Widget>[
        for (var i = 0; i < shown; i++)
          _chip(
            label: '${i + 1}',
            active: windows[i].active,
            onTap: () => onPick(windows[i]),
            onLongPress: onList,
          ),
        if (overflow)
          _chip(
            label: '+${windows.length - shown}',
            active: false,
            onTap: onList,
            onLongPress: onList,
            wide: true,
          ),
      ];

      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: _gap),
            chips[i],
          ],
        ],
      );
    });
  }

  Widget _chip({
    required String label,
    required bool active,
    required VoidCallback onTap,
    required VoidCallback onLongPress,
    bool wide = false,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        height: height,
        constraints: BoxConstraints(minWidth: wide ? height + 6 : height),
        padding: const EdgeInsets.symmetric(horizontal: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          // Cửa sổ đang ở trước trên thiết bị: tô đặc, nhìn là biết đang ở đâu.
          color: active ? DeckColors.live : DeckColors.bg,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: DeckColors.live, width: 1),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            height: 1,
            fontWeight: FontWeight.w700,
            color: active ? DeckColors.bg : DeckColors.text,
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
