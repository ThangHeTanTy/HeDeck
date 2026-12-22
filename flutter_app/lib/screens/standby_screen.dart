import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/perf.dart';
import '../services/deck_connection.dart';
import '../services/display_mode.dart';
import '../services/store.dart';
import '../theme.dart';

/// Chữ số lớn: Inter Display (đóng gói trong app).
const _display = 'HeDeckDisplay';

/// Bảng màu chữ của màn hình chờ: (màu trên, màu dưới) của dải chuyển màu.
const standbyColors = <(Color, Color)>[
  (Color(0xFFF4F1FF), Color(0xFFB9B2F2)), // tím nhạt
  (Color(0xFFFFE7C2), Color(0xFFEF9F27)), // hổ phách
  (Color(0xFFD9F7EC), Color(0xFF5DCAA5)), // ngọc
  (Color(0xFFDDEBFB), Color(0xFF85B7EB)), // xanh dương
  (Color(0xFFFFE0EB), Color(0xFFED93B1)), // hồng
  (Color(0xFFFFFFFF), Color(0xFFFFFFFF)), // trắng
];

const _panel = Color(0xFF111318);
const _panel2 = Color(0xFF1A1D24);
const _muted = Color(0xFF8A90A0);
const _coral = Color(0xFFFF6B5E);
const _nightRed = Color(0xFF8A1E1A);

/// Ban đêm (22:00–6:00): chữ đỏ mờ, không chói khi ngủ.
bool isNightHour(DateTime now) => now.hour >= 22 || now.hour < 6;

/// Màn hình chờ khi đặt điện thoại nằm ngang: đồng hồ toàn màn hình, như
/// StandBy của iPhone. Chạm vào màn hình hiện nút quay lại và nút tuỳ chỉnh,
/// vài giây không chạm thì chúng tự ẩn.
class StandbyScreen extends StatefulWidget {
  const StandbyScreen({super.key});

  @override
  State<StandbyScreen> createState() => _StandbyScreenState();
}

class _StandbyScreenState extends State<StandbyScreen> {
  late final DeckConnection _conn;
  late final Store _store;
  Timer? _tick;
  Timer? _hide;
  DateTime _now = DateTime.now();
  bool _controls = true;

  /// Kiểu "đồng hồ + máy tính" cần số đo và bài đang phát.
  bool _watching = false;
  final Map<String, List<double?>> _history = {};
  void Function(PerfSample)? _prevOnPerf;

  @override
  void initState() {
    super.initState();
    _conn = context.read<DeckConnection>();
    _store = context.read<Store>();
    _store.addListener(_syncWatch);
    _syncWatch();
    _scheduleTick();
    _showControls();
    // Đồng hồ đứng yên cả đêm thì không cần 120 Hz.
    setHighRefresh(false);
  }

  @override
  void dispose() {
    setHighRefresh(_store.highRefresh);
    _tick?.cancel();
    _hide?.cancel();
    _store.removeListener(_syncWatch);
    _watch(false);
    super.dispose();
  }

  /// Nhịp đồng hồ: đúng đầu mỗi giây (hiện giây) hoặc mỗi phút.
  void _scheduleTick() {
    _tick?.cancel();
    final now = DateTime.now();
    final wait = _store.standby.seconds || _store.standby.style == 1
        ? 1000 - now.millisecond
        : (60 - now.second) * 1000 - now.millisecond;
    _tick = Timer(Duration(milliseconds: wait + 5), () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _scheduleTick();
    });
  }

  void _syncWatch() {
    _watch(_store.standby.style == 3);
    _scheduleTick();
    if (mounted) setState(() {});
  }

  void _watch(bool on) {
    if (on == _watching) return;
    _watching = on;
    if (on) {
      _prevOnPerf = _conn.onPerf;
      _conn.onPerf = _record;
      _conn.perfWatch(true, who: 'standby');
      _conn.nowPlayingWatch(true);
    } else {
      _conn.onPerf = _prevOnPerf;
      _conn.perfWatch(false, who: 'standby');
      _conn.nowPlayingWatch(false);
    }
  }

  void _record(PerfSample s) {
    void push(String k, double? v) {
      final l = _history.putIfAbsent(k, () => []);
      l.add(v);
      if (l.length > 40) l.removeAt(0);
    }

    push('cpu', s.cpuTemp);
    push('gpu', s.gpuTemp);
    push('fps', s.fps);
  }

  void _showControls() {
    if (!_controls) setState(() => _controls = true);
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controls = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<Store>().standby;
    final night = st.style == 2 || (st.night && isNightHour(_now));
    // Chống lưu ảnh trên màn OLED: cả khối xê dịch vài điểm ảnh mỗi phút.
    final m = _now.minute + _now.hour * 60;
    final drift = Offset(math.sin(m * 0.7) * 6, math.cos(m * 0.9) * 5);

    Widget face;
    if (night) {
      face = _NightFace(now: _now, st: st);
    } else {
      face = switch (st.style) {
        1 => _AnalogCalendarFace(now: _now),
        3 => _ClockPcFace(now: _now, st: st, history: _history),
        _ => _BigFace(now: _now, st: st),
      };
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _showControls(),
        child: Stack(children: [
          Positioned.fill(
            child: Transform.translate(offset: drift, child: face),
          ),
          Positioned(
            left: 12,
            top: 12,
            child: SafeArea(
              child: _Overlay(
                visible: _controls,
                icon: Icons.arrow_back_rounded,
                tooltip: t('Về deck'),
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
          Positioned(
            right: 12,
            top: 12,
            child: SafeArea(
              child: _Overlay(
                visible: _controls,
                icon: Icons.tune_rounded,
                tooltip: t('Tuỳ chỉnh màn hình chờ'),
                onTap: () => showStandbySettings(context),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Nút tròn mờ trên nền đen, ẩn/hiện mượt. Lúc ẩn thì không bấm nhầm được.
class _Overlay extends StatelessWidget {
  final bool visible;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _Overlay(
      {required this.visible,
      required this.icon,
      required this.tooltip,
      required this.onTap});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          opacity: visible ? 1 : 0,
          child: Material(
            color: Colors.white.withValues(alpha: 0.12),
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: tooltip,
              icon: Icon(icon, color: Colors.white70),
              onPressed: onTap,
            ),
          ),
        ),
      );
}

// ------------------------------------------------------------ định dạng

String _two(int v) => v.toString().padLeft(2, '0');

/// (giờ:phút, giây, buổi) theo thiết lập 12/24 giờ.
(String, String, String) _clock(DateTime now, StandbySettings st) {
  var h = now.hour;
  var suffix = '';
  if (!st.h24) {
    suffix = L10n.current == AppLang.en
        ? (h < 12 ? 'AM' : 'PM')
        : (h < 12 ? 'SA' : 'CH');
    h = h % 12 == 0 ? 12 : h % 12;
  }
  final hh = st.h24 ? _two(h) : '$h';
  return ('$hh:${_two(now.minute)}', _two(now.second), suffix);
}

const _viDays = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ Nhật'
];
const _enDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday'
];
const _enMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December'
];

/// "Chủ Nhật, 6 tháng 12" / "Sunday, December 6".
String standbyDate(DateTime d) => L10n.current == AppLang.en
    ? '${_enDays[d.weekday - 1]}, ${_enMonths[d.month - 1]} ${d.day}'
    : '${_viDays[d.weekday - 1]}, ${d.day} tháng ${d.month}';

/// Chữ số giờ chuyển màu, tự co cho vừa chỗ.
class _Digits extends StatelessWidget {
  final String text;
  final (Color, Color) colors;
  final FontWeight weight;
  static const size = 300.0;
  const _Digits(this.text,
      {required this.colors, this.weight = FontWeight.w800});

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.contain,
        child: ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors.$1, colors.$2],
          ).createShader(r),
          child: Text(text,
              maxLines: 1,
              style: TextStyle(
                fontFamily: _display,
                fontSize: size,
                fontWeight: weight,
                height: 1,
                letterSpacing: -size * 0.02,
                color: Colors.white,
                fontFeatures: const [FontFeature.tabularFigures()],
              )),
        ),
      );
}

/// Giờ kèm giây nhỏ và buổi (12 giờ) bên phải.
Widget _timeBlock(DateTime now, StandbySettings st, (Color, Color) colors,
    {FontWeight weight = FontWeight.w800}) {
  final (hm, ss, suffix) = _clock(now, st);
  final extras = [if (st.seconds) ss, if (suffix.isNotEmpty) suffix];
  return FittedBox(
    fit: BoxFit.contain,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
            height: 300, child: _Digits(hm, colors: colors, weight: weight)),
        if (extras.isNotEmpty) ...[
          const SizedBox(width: 18),
          Padding(
            padding: const EdgeInsets.only(bottom: 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in extras)
                  Text(e,
                      style: TextStyle(
                          fontFamily: _display,
                          fontSize: 64,
                          fontWeight: FontWeight.w700,
                          height: 1.05,
                          color: colors.$2.withValues(alpha: 0.7),
                          fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

// ----------------------------------------------------------- kiểu 1: số lớn

class _BigFace extends StatelessWidget {
  final DateTime now;
  final StandbySettings st;
  const _BigFace({required this.now, required this.st});

  @override
  Widget build(BuildContext context) {
    final colors = standbyColors[st.color];
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 30,
            child: st.date
                ? Padding(
                    padding: const EdgeInsets.only(left: 52),
                    child: Text(standbyDate(now),
                        style: TextStyle(
                            color: colors.$2,
                            fontSize: 20,
                            fontWeight: FontWeight.w600)),
                  )
                : null,
          ),
          Expanded(child: Center(child: _timeBlock(now, st, colors))),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------- kiểu 3: đêm

class _NightFace extends StatelessWidget {
  final DateTime now;
  final StandbySettings st;
  const _NightFace({required this.now, required this.st});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(40, 50, 40, 40),
        child: Center(
          child: _timeBlock(now, st, (_nightRed, _nightRed),
              weight: FontWeight.w300),
        ),
      );
}

// ---------------------------------------------------- kiểu 2: kim + lịch

class _AnalogCalendarFace extends StatelessWidget {
  final DateTime now;
  const _AnalogCalendarFace({required this.now});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= box.maxHeight;
      final children = [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
                color: _panel, borderRadius: BorderRadius.circular(34)),
            padding: const EdgeInsets.all(18),
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: CustomPaint(painter: _AnalogPainter(now)),
              ),
            ),
          ),
        ),
        SizedBox(width: wide ? 14 : 0, height: wide ? 0 : 14),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
                color: _panel, borderRadius: BorderRadius.circular(34)),
            padding: const EdgeInsets.fromLTRB(26, 22, 26, 16),
            child: _Calendar(now: now),
          ),
        ),
      ];
      return Padding(
        padding: const EdgeInsets.all(16),
        child: wide ? Row(children: children) : Column(children: children),
      );
    });
  }
}

class _AnalogPainter extends CustomPainter {
  final DateTime now;
  _AnalogPainter(this.now);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0B0C10));
    for (var i = 0; i < 60; i++) {
      final a = i * 6 * math.pi / 180;
      final big = i % 5 == 0;
      final r1 = r * (big ? 0.84 : 0.89), r2 = r * 0.95;
      canvas.drawLine(
        c + Offset(math.sin(a) * r1, -math.cos(a) * r1),
        c + Offset(math.sin(a) * r2, -math.cos(a) * r2),
        Paint()
          ..color = big ? const Color(0xFFE8EAF0) : const Color(0xFF555A66)
          ..strokeWidth = r * (big ? 0.026 : 0.013)
          ..strokeCap = StrokeCap.round,
      );
    }
    for (var n = 1; n <= 12; n++) {
      final a = n * 30 * math.pi / 180;
      final tp = TextPainter(
        text: TextSpan(
            text: '$n',
            style: TextStyle(
                fontFamily: _display,
                fontWeight: FontWeight.w700,
                fontSize: r * 0.17,
                color: const Color(0xFFE8EAF0))),
        textDirection: TextDirection.ltr,
      )..layout();
      final p = c + Offset(math.sin(a) * r * 0.69, -math.cos(a) * r * 0.69);
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
    void hand(double deg, double len, double w, Color color) {
      final a = deg * math.pi / 180;
      canvas.drawLine(
          c,
          c + Offset(math.sin(a) * len, -math.cos(a) * len),
          Paint()
            ..color = color
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round);
    }

    final h = now.hour % 12 + now.minute / 60;
    hand(h * 30, r * 0.46, r * 0.06, const Color(0xFFF2F0FF));
    hand((now.minute + now.second / 60) * 6, r * 0.72, r * 0.04,
        const Color(0xFFF2F0FF));
    hand(now.second * 6.0, r * 0.8, r * 0.016, _coral);
    canvas.drawCircle(c, r * 0.045, Paint()..color = _coral);
  }

  @override
  bool shouldRepaint(_AnalogPainter old) => old.now != now;
}

class _Calendar extends StatelessWidget {
  final DateTime now;
  const _Calendar({required this.now});

  @override
  Widget build(BuildContext context) {
    final en = L10n.current == AppLang.en;
    final head = en
        ? '${_enMonths[now.month - 1].toUpperCase()} · ${_enDays[now.weekday - 1].toUpperCase()}'
        : 'THÁNG ${now.month} · ${_viDays[now.weekday - 1].toUpperCase()}';
    final first = DateTime(now.year, now.month, 1);
    final days = DateTime(now.year, now.month + 1, 0).day;
    final lead = first.weekday - 1; // tuần bắt đầu thứ Hai
    final names = en
        ? ['M', 'T', 'W', 'T', 'F', 'S', 'S']
        : ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
    final cells = <int?>[
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= days; d++) d,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(head,
            style: const TextStyle(
                color: _coral,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5)),
        Text('${now.day}',
            style: const TextStyle(
                fontFamily: _display,
                color: Colors.white,
                fontSize: 58,
                fontWeight: FontWeight.w700,
                height: 1.1)),
        const SizedBox(height: 6),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final rows = cells.length ~/ 7 + 1;
            final cell = math.min(box.maxHeight / rows, box.maxWidth / 7);
            Widget box2(Widget child) => SizedBox(
                width: box.maxWidth / 7,
                height: cell,
                child: Center(child: child));
            return Column(children: [
              Row(children: [
                for (final n in names)
                  box2(Text(n,
                      style: const TextStyle(
                          color: Color(0xFF6F7584),
                          fontSize: 12,
                          fontWeight: FontWeight.w600))),
              ]),
              for (var r = 0; r < cells.length ~/ 7; r++)
                Row(children: [
                  for (final d in cells.sublist(r * 7, r * 7 + 7))
                    box2(d == null
                        ? const SizedBox()
                        : d == now.day
                            ? Container(
                                width: cell * 0.86,
                                height: cell * 0.86,
                                alignment: Alignment.center,
                                decoration: const BoxDecoration(
                                    color: _coral, shape: BoxShape.circle),
                                child: Text('$d',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700)),
                              )
                            : Text('$d',
                                style: const TextStyle(
                                    color: Color(0xFF9AA0AD), fontSize: 14))),
                ]),
            ]);
          }),
        ),
      ],
    );
  }
}

// --------------------------------------------- kiểu 4: đồng hồ + máy tính

class _ClockPcFace extends StatelessWidget {
  final DateTime now;
  final StandbySettings st;
  final Map<String, List<double?>> history;
  const _ClockPcFace(
      {required this.now, required this.st, required this.history});

  @override
  Widget build(BuildContext context) {
    final colors = standbyColors[st.color];
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= box.maxHeight;
      final clock = Container(
        decoration: BoxDecoration(
            color: _panel, borderRadius: BorderRadius.circular(34)),
        padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 22),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: _timeBlock(now, st, (colors.$1, colors.$1),
                  weight: FontWeight.w700),
            ),
            if (st.date) ...[
              const SizedBox(height: 8),
              Text(standbyDate(now),
                  style: TextStyle(
                      color: colors.$2,
                      fontSize: 19,
                      fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      );
      final children = [
        Expanded(flex: 11, child: clock),
        SizedBox(width: wide ? 14 : 0, height: wide ? 0 : 14),
        Expanded(flex: 10, child: _PcPanel(history: history)),
      ];
      return Padding(
        padding: const EdgeInsets.all(16),
        child: wide ? Row(children: children) : Column(children: children),
      );
    });
  }
}

class _PcPanel extends StatelessWidget {
  final Map<String, List<double?>> history;
  const _PcPanel({required this.history});

  @override
  Widget build(BuildContext context) {
    final conn = context.watch<DeckConnection>();
    return ListenableBuilder(
      listenable: Listenable.merge([conn.perfLive, conn.latency]),
      builder: (context, _) => _panelFor(conn),
    );
  }

  Widget _panelFor(DeckConnection conn) {
    final p = conn.perf;
    String deg(double? v) => v == null ? '—' : '${v.round()}°';
    return Container(
      decoration:
          BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(34)),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(children: [
        Row(children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: conn.isOnline ? DeckColors.live : _muted,
                  shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(conn.hostName.isEmpty ? 'PC' : conn.hostName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
          ),
          if (conn.isOnline && conn.latencyMs != null)
            Text(
                '${conn.viaRemote ? 'Tailscale' : 'Wi-Fi'} · ${conn.latencyMs} ms',
                style: const TextStyle(color: _muted, fontSize: 12)),
        ]),
        const SizedBox(height: 12),
        Expanded(
          child: Row(children: [
            _Stat(
                'CPU',
                deg(p?.cpuTemp),
                p?.cpuLoad,
                t('tải {0}%', [p?.cpuLoad?.round() ?? '—']),
                const Color(0xFF85B7EB),
                history['cpu']),
            const SizedBox(width: 8),
            _Stat(
                'GPU',
                deg(p?.gpuTemp),
                p?.gpuLoad,
                t('tải {0}%', [p?.gpuLoad?.round() ?? '—']),
                const Color(0xFF97C459),
                history['gpu']),
            const SizedBox(width: 8),
            _Stat(
                'FPS',
                p?.fps == null ? '—' : '${p!.fps!.round()}',
                p?.fps == null ? null : math.min(100, p!.fps! / 2.4),
                (p?.fpsApp ?? '').replaceAll('.exe', ''),
                const Color(0xFFAFA9EC),
                history['fps']),
          ]),
        ),
        const SizedBox(height: 10),
        const _Music(),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value, sub;
  final double? load;
  final Color color;
  final List<double?>? history;
  const _Stat(
      this.label, this.value, this.load, this.sub, this.color, this.history);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: _panel2, borderRadius: BorderRadius.circular(16)),
        child: Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 44,
            child:
                CustomPaint(painter: _SparkPainter(history ?? const [], color)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: _muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: TextStyle(
                          fontFamily: _display,
                          color: color,
                          fontSize: 30,
                          fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: ((load ?? 0) / 100).clamp(0.0, 1.0),
                    minHeight: 5,
                    color: color,
                    backgroundColor: const Color(0xFF2F343F),
                  ),
                ),
                const SizedBox(height: 4),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 11)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  final List<double?> values;
  final Color color;
  _SparkPainter(this.values, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final known = values.whereType<double>().toList();
    if (known.length < 2) return;
    final lo = known.reduce(math.min), hi = known.reduce(math.max);
    final span = math.max(1.0, hi - lo);
    final pts = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) continue;
      pts.add(Offset(i / math.max(1, values.length - 1) * size.width,
          size.height - 4 - (v - lo) / span * (size.height - 10)));
    }
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final area = Path.from(line)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = color.withValues(alpha: 0.13));
    canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => true;
}

/// Bài đang phát trên máy tính và nút điều khiển nhạc/âm lượng.
class _Music extends StatelessWidget {
  const _Music();

  @override
  Widget build(BuildContext context) {
    final conn = context.read<DeckConnection>();
    return ValueListenableBuilder<NowPlaying?>(
      valueListenable: conn.nowPlaying,
      builder: (context, np, _) {
        final title = np?.hasTrack == true ? np!.title : t('Nhạc trên PC');
        final parts = [
          if (np?.hasTrack == true && np!.artist.isNotEmpty) np.artist,
          if (np?.hasTrack == true && np!.app.isNotEmpty) np.app,
          if (np?.hasTrack != true && np?.volume != null)
            t('âm lượng {0}%', [np!.volume]),
        ];
        final playing = np?.playing ?? false;
        Widget btn(IconData icon, String action, {double size = 24}) =>
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              icon: Icon(icon, color: Colors.white, size: size),
              onPressed: () {
                HapticFeedback.selectionClick();
                conn.media(action);
              },
            );
        return Container(
          decoration: BoxDecoration(
              color: _panel2, borderRadius: BorderRadius.circular(18)),
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: const LinearGradient(
                    colors: [Color(0xFF7F77DD), Color(0xFFED93B1)]),
              ),
              child: Icon(
                  playing ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
                  color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                  if (parts.isNotEmpty)
                    Text(parts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 12)),
                ],
              ),
            ),
            btn(Icons.volume_down_rounded, 'voldown', size: 22),
            btn(Icons.skip_previous_rounded, 'prev'),
            btn(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                'playpause',
                size: 28),
            btn(Icons.skip_next_rounded, 'next'),
            btn(Icons.volume_up_rounded, 'volup', size: 22),
          ]),
        );
      },
    );
  }
}

// ------------------------------------------------------------ tuỳ chỉnh

/// Bảng tuỳ chỉnh màn hình chờ. Đổi gì lưu ngay, màn hình chờ đổi theo.
Future<void> showStandbySettings(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: DeckColors.surface,
      builder: (ctx) => const _StandbySettingsSheet(),
    );

class _StandbySettingsSheet extends StatelessWidget {
  const _StandbySettingsSheet();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final st = store.standby;
    void set(StandbySettings v) => store.setStandby(v);
    final label = TextStyle(color: DeckColors.text, fontSize: 14);
    final sub = TextStyle(color: DeckColors.muted, fontSize: 12);

    Widget toggle(String title, bool value, ValueChanged<bool> onChanged,
            {String? note}) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(title, style: label),
          subtitle: note == null ? null : Text(note, style: sub),
          value: value,
          onChanged: onChanged,
        );

    final styleNames = [
      t('Số lớn'),
      t('Kim + lịch'),
      t('Ban đêm'),
      t('Đồng hồ + máy tính'),
    ];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.92),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          children: [
            Text(t('Màn hình chờ'),
                style: TextStyle(
                    color: DeckColors.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Row(children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () => set(st.copyWith(style: i)),
                    child: Column(children: [
                      AspectRatio(
                        aspectRatio: 2.1,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: st.style == i
                                    ? DeckColors.accent
                                    : DeckColors.line,
                                width: st.style == i ? 2 : 1),
                          ),
                          alignment: Alignment.center,
                          child: _StyleThumb(i, standbyColors[st.color]),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(styleNames[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: st.style == i
                                  ? DeckColors.text
                                  : DeckColors.muted,
                              fontSize: 11)),
                    ]),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: Text(t('Màu chữ'), style: label)),
              for (var i = 0; i < standbyColors.length; i++)
                GestureDetector(
                  onTap: () => set(st.copyWith(color: i)),
                  child: Container(
                    margin: const EdgeInsets.only(left: 8),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [standbyColors[i].$1, standbyColors[i].$2]),
                      border: st.color == i
                          ? Border.all(color: DeckColors.text, width: 2.5)
                          : null,
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            toggle(
                t('Đồng hồ 24 giờ'), st.h24, (v) => set(st.copyWith(h24: v))),
            toggle(t('Hiện giây'), st.seconds,
                (v) => set(st.copyWith(seconds: v))),
            toggle(t('Hiện ngày'), st.date, (v) => set(st.copyWith(date: v))),
            toggle(t('Chế độ đêm'), st.night, (v) => set(st.copyWith(night: v)),
                note: t('22:00 – 6:00: chữ đỏ mờ, không chói')),
            const SizedBox(height: 4),
            Text(t('Tự vào màn hình chờ'), style: label),
            Text(
                t('khi không chạm vào deck (điện thoại Android: khi đang sạc)'),
                style: sub),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (final m in StandbySettings.autoChoices)
                  ButtonSegment(
                      value: m,
                      label: Text(m == 0 ? t('Tắt') : t('{0} phút', [m]))),
              ],
              selected: {st.autoMinutes},
              onSelectionChanged: (s) => set(st.copyWith(autoMinutes: s.first)),
            ),
            const SizedBox(height: 10),
            Text(
                t('Chạm vào màn hình chờ để hiện nút quay lại và nút tuỳ chỉnh.'),
                style: sub),
          ],
        ),
      ),
    );
  }
}

/// Hình thu nhỏ của từng kiểu trong bảng tuỳ chỉnh.
class _StyleThumb extends StatelessWidget {
  final int style;
  final (Color, Color) colors;
  const _StyleThumb(this.style, this.colors);

  @override
  Widget build(BuildContext context) {
    TextStyle digits(Color c, FontWeight w) =>
        TextStyle(fontFamily: _display, fontSize: 22, fontWeight: w, color: c);
    return switch (style) {
      1 => const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.schedule_rounded, color: Colors.white70, size: 20),
          SizedBox(width: 4),
          Icon(Icons.calendar_month_rounded, color: _coral, size: 20),
        ]),
      2 => Text('21:47', style: digits(_nightRed, FontWeight.w300)),
      3 => Row(mainAxisSize: MainAxisSize.min, children: [
          Text('21', style: digits(colors.$1, FontWeight.w700)),
          const SizedBox(width: 4),
          const Icon(Icons.memory_rounded, color: Colors.white54, size: 18),
        ]),
      _ => Text('21:47', style: digits(colors.$2, FontWeight.w800)),
    };
  }
}
