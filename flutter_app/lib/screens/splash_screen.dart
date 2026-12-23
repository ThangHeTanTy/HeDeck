import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../services/store.dart';
import '../theme.dart';
import '../widgets/clown_logo.dart';
import 'deck_screen.dart';
import 'pair_screen.dart';

/// Gốc của app: màn hình chính luôn được dựng sẵn, màn hình mở đầu chỉ là một
/// lớp phủ bên trên rồi mờ dần đi.
///
/// Bản trước dùng `Navigator.pushReplacement` gọi từ lời gọi lại khi hoạt ảnh
/// kết thúc. Cả việc chuyển màn hình treo vào đúng một sự kiện: nó không chạy
/// thì app kẹt vĩnh viễn ở nền tối, không lỗi, không cách nào thoát. Cách này
/// không có điểm chết đó — màn hình chính đã nằm sẵn dưới lớp phủ ngay từ đầu.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _showOverlay = true;

  void _dismiss() {
    if (mounted && _showOverlay) {
      setState(() => _showOverlay = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final paired = context.watch<Store>().isPaired;
    // Chuỗi giao diện được dịch lúc dựng widget, nên đổi ngôn ngữ thì dựng
    // lại cả màn hình chính bằng một khoá mới. Lớp phủ mở đầu nằm ngoài khoá
    // này nên không chạy lại hoạt ảnh.
    final lang = context.select<Store, AppLang>((s) => s.lang);
    final theme = context.select<Store, String>((s) => s.themeKey);
    // Đổi sang máy tính khác: dựng lại deck từ đầu (kết nối máy mới).
    final pc = context.select<Store, String>((s) => s.profileId);

    return Material(
      color: DeckColors.bg,
      child: Stack(
        // expand: ép màn hình bên dưới nhận đúng kích thước toàn màn hình.
        // Stack mặc định đưa ràng buộc lỏng, con có thể tự co lại thành rỗng —
        // và một Scaffold rỗng nhìn y hệt màn hình đen.
        fit: StackFit.expand,
        children: [
          // Màn hình chính dựng ngay từ đầu, nằm dưới lớp phủ
          KeyedSubtree(
            // Màu cũng đọc lúc dựng widget, nên đổi chủ đề cũng cần khoá mới.
            key: ValueKey('$lang-$theme-$pc'),
            child: paired ? const DeckScreen() : const PairScreen(),
          ),

          if (_showOverlay) _SplashOverlay(onDone: _dismiss),
        ],
      ),
    );
  }
}

/// Màu của màn hình mở đầu. Cố định, không theo chủ đề: lúc này còn chưa đọc
/// cấu hình, và phải khớp với nền cửa sổ Android vẽ trước khi Flutter chạy.
const bootBackground = Color(0xFF0F1218);
const bootText = Color(0xFFF2F4F9);

/// Lớp phủ mở đầu: chú hề đứng đó từ màn hình khởi động, nhún nhẹ một cái
/// rồi mờ đi để lộ deck bên dưới. Ngắn thôi — mở deck là để bấm nút.
class _SplashOverlay extends StatefulWidget {
  final VoidCallback onDone;
  const _SplashOverlay({required this.onDone});

  @override
  State<_SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<_SplashOverlay>
    with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 620);

  late final AnimationController _c;
  late final Animation<double> _pop;
  late final Animation<double> _fadeOut;

  Timer? _safety;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: _total);
    _pop = CurvedAnimation(
        parent: _c, curve: const Interval(0, 0.55, curve: Curves.easeOutBack));
    _fadeOut = CurvedAnimation(
        parent: _c, curve: const Interval(0.55, 1, curve: Curves.easeOut));

    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _finish('hoạt ảnh xong');
    });

    // Lưới an toàn: dù hoạt ảnh có trục trặc gì, lớp phủ vẫn phải biến mất.
    // Không bao giờ để người dùng ngồi nhìn một màn hình đứng yên.
    _safety = Timer(_total + const Duration(seconds: 2), () {
      _finish('hết thời gian chờ');
    });

    _c.forward();
  }

  void _finish(String reason) {
    if (_done) return;
    _done = true;
    _safety?.cancel();
    debugPrint('HeDeck: bỏ màn hình mở đầu ($reason)');
    widget.onDone();
  }

  @override
  void dispose() {
    _safety?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final gone = _fadeOut.value;
        // Đang mờ đi thì bấm được deck bên dưới luôn, khỏi chờ.
        return IgnorePointer(
          ignoring: gone > 0,
          child: Opacity(
            opacity: 1 - gone,
            child: ColoredBox(
              color: bootBackground,
              child: Center(
                child: Transform.scale(
                  scale: 0.9 + 0.1 * _pop.value + 0.12 * gone,
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClownLogo(size: 108, shadow: false),
                      SizedBox(height: 14),
                      Text(
                        'HeDeck',
                        style: TextStyle(
                          color: bootText,
                          fontSize: 27,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
