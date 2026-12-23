import 'package:flutter/material.dart';

import 'deck_tile_view.dart';

/// Mở [page] bung ra từ đúng chỗ của widget [from] (một ô thư mục), đóng thì
/// thu về lại đó. Xoay màn hình giữa chừng thì thu về giữa.
Route<T> expandRoute<T>(BuildContext from, Widget page) {
  final box = from.findRenderObject();
  final screen = MediaQuery.sizeOf(from);
  final origin = box is RenderBox && box.hasSize && box.attached
      ? box.localToGlobal(Offset.zero) & box.size
      : null;

  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 230),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, animation, __, child) => _Expand(
      animation: animation,
      origin: origin,
      screen: screen,
      child: child,
    ),
  );
}

class _Expand extends StatefulWidget {
  final Animation<double> animation;

  /// Chỗ của ô lúc bấm, tính trên màn hình cỡ [screen].
  final Rect? origin;
  final Size screen;
  final Widget child;

  const _Expand({
    required this.animation,
    required this.origin,
    required this.screen,
    required this.child,
  });

  @override
  State<_Expand> createState() => _ExpandState();
}

class _ExpandState extends State<_Expand> {
  /// Mở hay đóng đều đi nhanh rồi êm dần lúc tới nơi.
  late final _move = CurvedAnimation(
    parent: widget.animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  late final _fade = widget.animation
      .drive(CurveTween(curve: const Interval(0, 0.4, curve: Curves.easeOut)));

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final full = Offset.zero & size;
    final start = widget.origin != null && size == widget.screen
        ? widget.origin!
        : Rect.fromCenter(
            center: full.center,
            width: size.width * 0.5,
            height: size.height * 0.5);
    final radius = DeckTileView.radiusFor(start.height);
    return AnimatedBuilder(
      animation: _move,
      child: SizedBox.fromSize(size: size, child: widget.child),
      builder: (context, child) => Stack(children: [
        Positioned.fromRect(
          rect: Rect.lerp(start, full, _move.value)!,
          child: FadeTransition(
            opacity: _fade,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius * (1 - _move.value)),
              clipBehavior:
                  widget.animation.isCompleted ? Clip.none : Clip.antiAlias,
              child: FittedBox(fit: BoxFit.cover, child: child),
            ),
          ),
        ),
      ]),
    );
  }
}
