import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/perf.dart';
import '../services/deck_connection.dart';
import '../theme.dart';

/// Màu riêng của từng phần, nhìn lướt là biết đang xem gì. Bản sáng dùng
/// màu đậm hơn cho đủ tương phản trên nền trắng.
Color _pick(int dark, int light) => Color(DeckColors.isDark ? dark : light);
Color get _fpsColor => _pick(0xFFAFA9EC, 0xFF5B50D6);
Color get _cpuColor => _pick(0xFF85B7EB, 0xFF2F6FB5);
Color get _gpuColor => _pick(0xFF97C459, 0xFF4E8A1F);
Color get _ramColor => _pick(0xFFED93B1, 0xFFC2477A);
Color get _ramColor2 => _pick(0xFFF0997B, 0xFFD0603A);

/// Màu trạng thái (Mát / Ấm / Nóng, Mượt / Ổn / Giật). Luôn đi kèm chữ —
/// không bao giờ để màu tự nói một mình.
Color get _good => DeckColors.live;
Color get _warning => DeckColors.warn;
Color get _critical => DeckColors.danger;

/// Chữ số lớn: Inter Display (đóng gói trong app, chỉ có chữ số và Latin).
const _display = 'HeDeckDisplay';

/// Tab Hiệu năng: FPS, nhiệt độ, mức tải CPU/GPU, RAM, mạng — kiểu màn hình
/// các cửa hàng dùng khi test cấu hình. Cập nhật mỗi giây, giữ 60 giây gần
/// nhất để vẽ đường xu hướng. Màn hình ngang: mọi thứ vừa một màn, không cuộn.
class PerfScreen extends StatefulWidget {
  const PerfScreen({super.key});

  @override
  State<PerfScreen> createState() => _PerfScreenState();
}

class _PerfScreenState extends State<PerfScreen> {
  static const _historyLength = 60;
  final Map<String, List<double?>> _history = {};
  late final DeckConnection _conn;

  @override
  void initState() {
    super.initState();
    _conn = context.read<DeckConnection>();
    _conn.onPerf = _record;
    _conn.perfWatch(true);
  }

  @override
  void dispose() {
    // Rời tab là báo agent thôi đo, trả lại trọn CPU cho game.
    _conn.onPerf = null;
    _conn.perfWatch(false);
    super.dispose();
  }

  void _record(PerfSample s) {
    void push(String key, double? v) {
      final list = _history.putIfAbsent(key, () => []);
      list.add(v);
      if (list.length > _historyLength) list.removeAt(0);
    }

    push('fps', s.fps);
    push('cpuTemp', s.cpuTemp);
    push('gpuTemp', s.gpuTemp);
    push('ram', s.ramPercent);
    push('down', s.netDown);
    push('up', s.netUp);
  }

  List<double?> _h(String key) => _history[key] ?? const [];

  @override
  Widget build(BuildContext context) {
    final conn = context.watch<DeckConnection>();
    return ValueListenableBuilder<PerfSample?>(
      valueListenable: conn.perfLive,
      builder: (context, s, _) => _screen(conn, s),
    );
  }

  Widget _screen(DeckConnection conn, PerfSample? s) {
    final Widget body;
    if (!conn.isOnline) {
      body = _Center(t('Chưa kết nối tới thiết bị'));
    } else if (conn.agentOutdated) {
      body = _Center(t(
          'HeDeck trên máy tính là bản cũ — mở cửa sổ HeDeck trên máy tính, bấm "Xem và cập nhật"'));
    } else if (s == null) {
      body = _Center(t('Đang đo…'), busy: true);
    } else {
      body = LayoutBuilder(
        builder: (context, box) =>
            box.maxWidth >= 720 ? _wide(s, box) : _narrow(s),
      );
    }

    return Scaffold(
      backgroundColor: DeckColors.bg,
      body: SafeArea(
        child: Column(children: [
          _header(conn, s),
          Expanded(child: body),
        ]),
      ),
    );
  }

  Widget _header(DeckConnection conn, PerfSample? s) {
    final app = s?.fpsApp.replaceAll('.exe', '') ?? '';
    final host = conn.hostName;
    return SizedBox(
      height: 50,
      child: Row(children: [
        IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: DeckColors.text),
          tooltip: t('Quay lại'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        Text(t('Hiệu năng'),
            style: TextStyle(
                color: DeckColors.text,
                fontSize: 17,
                fontWeight: FontWeight.w600)),
        if (app.isNotEmpty) ...[
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _fpsColor.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: _fpsColor, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(app,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: _fpsColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        ],
        const Spacer(),
        if (host.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Text('$host · ${t('cập nhật mỗi giây')}',
                style: TextStyle(color: DeckColors.muted, fontSize: 12)),
          ),
      ]),
    );
  }

  // ------------------------------------------------------------- bố cục

  /// Màn hình ngang: ba cột, vừa một màn. Lời nhắc cài phần mềm (nếu thiếu)
  /// nằm dưới, cuộn xuống mới thấy.
  Widget _wide(PerfSample s, BoxConstraints box) {
    final hints = _hints(s);
    final gridHeight = math.max(300.0, box.maxHeight - 12);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(children: [
        SizedBox(
          height: gridHeight,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: 112, child: _fpsCard(s, chartHeight: 120)),
            const SizedBox(width: 10),
            Expanded(
              flex: 100,
              child: Column(children: [
                Expanded(flex: 26, child: _cpuCard(s)),
                const SizedBox(height: 10),
                Expanded(flex: 10, child: _ramCard(s)),
              ]),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 100,
              child: Column(children: [
                Expanded(flex: 26, child: _gpuCard(s)),
                const SizedBox(height: 10),
                Expanded(flex: 10, child: _netCard(s)),
              ]),
            ),
          ]),
        ),
        ...hints,
      ]),
    );
  }

  /// Màn hình dọc: các thẻ xếp chồng, cuộn được.
  Widget _narrow(PerfSample s) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      children: [
        SizedBox(height: 300, child: _fpsCard(s, chartHeight: 130)),
        const SizedBox(height: 10),
        SizedBox(height: 230, child: _cpuCard(s)),
        const SizedBox(height: 10),
        SizedBox(height: 230, child: _gpuCard(s)),
        const SizedBox(height: 10),
        SizedBox(height: 110, child: _ramCard(s)),
        const SizedBox(height: 10),
        SizedBox(height: 110, child: _netCard(s)),
        ..._hints(s),
      ],
    );
  }

  // ----------------------------------------------------------------- thẻ

  Widget _fpsCard(PerfSample s, {required double chartHeight}) {
    final history = _h('fps');
    final known = history.whereType<double>().toList();
    final top = known.fold<double>(60, math.max);
    final fps = s.fps;
    final (Color, String)? badge = fps == null
        ? null
        : fps >= 90
            ? (_good, t('Mượt'))
            : fps >= 45
                ? (_warning, t('Ổn'))
                : (_critical, t('Giật'));
    final range = known.isEmpty
        ? '—'
        : '${known.reduce(math.min).round()}–${known.reduce(math.max).round()}';
    return _Card(
      title: 'FPS',
      chip: badge == null ? null : _Chip(badge.$1, badge.$2),
      background: _AreaChart(
          values: history, min: 0, max: top * 1.15, color: _fpsColor),
      backgroundHeight: chartHeight,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: _GradientText(
                fps == null ? '—' : fps.round().toString(),
                size: 88,
                colors: [DeckColors.text, _fpsColor],
              ),
            ),
            const SizedBox(width: 6),
            Text('fps',
                style: TextStyle(
                    color: DeckColors.muted,
                    fontSize: 18,
                    fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(spacing: 18, runSpacing: 6, children: [
          _Fact('1% LOW', s.low1 == null ? '—' : '${s.low1!.round()}'),
          _Fact(
              'FRAMETIME',
              s.frameTime == null
                  ? '—'
                  : '${s.frameTime!.toStringAsFixed(1)} ms'),
          _Fact(t('60 GIÂY'), range),
        ]),
      ],
    );
  }

  Widget _cpuCard(PerfSample s) {
    final clock = s.cpuClock == null
        ? '—'
        : '${(s.cpuClock! / 1000).toStringAsFixed(2)} GHz';
    return _Card(
      title: 'CPU',
      chip: _tempChip(s.cpuTemp, warnAt: 70, critAt: 85),
      children: [
        Expanded(
          child: Row(children: [
            _Ring(
              value: s.cpuLoad,
              colors: [_pick(0xFFB9D6F5, 0xFF6FA3DA), _cpuColor],
              sub: t('tải CPU'),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Fact(t('XUNG'), clock),
                  const SizedBox(height: 6),
                  _Fact(t('CÔNG SUẤT'), _unit(s.cpuPower, 'W')),
                ],
              ),
            ),
          ]),
        ),
        if (s.cpuCores.isNotEmpty) ...[
          Text(t('{0} LUỒNG', [s.cpuCores.length]), style: _label),
          const SizedBox(height: 4),
          SizedBox(height: 30, child: _CoreBars(s.cpuCores, _cpuColor)),
        ],
      ],
    );
  }

  Widget _gpuCard(PerfSample s) {
    final clock = s.gpuClock == null
        ? '—'
        : '${(s.gpuClock! / 1000).toStringAsFixed(2)} GHz';
    final vram = s.vramUsed == null || s.vramTotal == null
        ? null
        : s.vramUsed! / math.max(0.1, s.vramTotal!);
    final name = s.gpuName
        .replaceAll('NVIDIA ', '')
        .replaceAll('GeForce ', '')
        .replaceAll('AMD ', '')
        .replaceAll('Radeon ', '');
    return _Card(
      title: 'GPU',
      chip: _tempChip(s.gpuTemp, warnAt: 70, critAt: 83),
      children: [
        Expanded(
          child: Row(children: [
            _Ring(
              value: s.gpuLoad,
              colors: [_pick(0xFFC9E59A, 0xFF7DB548), DeckColors.live],
              sub: t('tải GPU'),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Fact(t('XUNG'), clock),
                  const SizedBox(height: 4),
                  _Fact(t('CÔNG SUẤT'), _unit(s.gpuPower, 'W')),
                  const SizedBox(height: 4),
                  _Fact(t('QUẠT'), _pct(s.gpuFan)),
                ],
              ),
            ),
          ]),
        ),
        Row(children: [
          Expanded(
            child: Text(name.isEmpty ? 'VRAM' : 'VRAM · $name',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: _label),
          ),
          Text(
              s.vramUsed == null || s.vramTotal == null
                  ? '—'
                  : '${s.vramUsed!.toStringAsFixed(1)} / '
                      '${s.vramTotal!.toStringAsFixed(0)} GB',
              style: _value(13)),
        ]),
        const SizedBox(height: 6),
        _Bar(vram, [_gpuColor, DeckColors.live]),
      ],
    );
  }

  Widget _ramCard(PerfSample s) {
    return _Card(
      title: 'RAM',
      chip: Text(_pct(s.ramPercent), style: _value(14)),
      background: _AreaChart(
          values: _h('ram'), min: 0, max: 100, color: _ramColor, line: 1.5),
      backgroundHeight: 26,
      children: [
        _Bar(s.ramPercent == null ? null : s.ramPercent! / 100,
            [_ramColor, _ramColor2]),
        const SizedBox(height: 5),
        Text(
            s.ramUsed == null || s.ramTotal == null
                ? '—'
                : t('{0} / {1} GB đang dùng', [
                    s.ramUsed!.toStringAsFixed(1),
                    s.ramTotal!.toStringAsFixed(0)
                  ]),
            style: TextStyle(color: DeckColors.muted, fontSize: 12)),
      ],
    );
  }

  Widget _netCard(PerfSample s) {
    final down = _h('down'), up = _h('up');
    final top =
        [...down, ...up].whereType<double>().fold<double>(64 * 1024, math.max);
    return _Card(
      title: t('MẠNG'),
      background: Stack(children: [
        _AreaChart(
            values: down, min: 0, max: top * 1.1, color: _cpuColor, line: 1.5),
        _AreaChart(
            values: up,
            min: 0,
            max: top * 1.1,
            color: _gpuColor,
            line: 1.5,
            fill: false),
      ]),
      backgroundHeight: 26,
      children: [
        Row(children: [
          Expanded(
              child: _Fact(t('TẢI XUỐNG'), _speed(s.netDown),
                  icon: Icons.arrow_downward_rounded, iconColor: _cpuColor)),
          Expanded(
              child: _Fact(t('TẢI LÊN'), _speed(s.netUp),
                  icon: Icons.arrow_upward_rounded, iconColor: _gpuColor)),
        ]),
      ],
    );
  }

  Widget? _tempChip(double? temp, {required int warnAt, required int critAt}) {
    if (temp == null) return null;
    final v = temp.round();
    final (color, word) = v >= critAt
        ? (_critical, t('Nóng'))
        : v >= warnAt
            ? (_warning, t('Ấm'))
            : (_good, t('Mát'));
    return _Chip(color, '$word · $v°C');
  }

  /// Lời nhắc cài phần mềm còn thiếu, chỉ hiện đúng phần đang thiếu.
  List<Widget> _hints(PerfSample s) {
    final tips = <(IconData, String)>[
      if (!s.hasRtss)
        (
          Icons.speed_rounded,
          t('FPS cần RivaTuner Statistics Server (RTSS) — cài kèm MSI Afterburner. Mở RTSS trước khi vào game, FPS hiện sau vài giây.')
        ),
      if (!s.hasLhm)
        (
          Icons.thermostat_rounded,
          t('Nhiệt độ, xung và công suất CPU cần LibreHardwareMonitor: chạy bằng quyền Administrator, vào Options → Remote Web Server → Run (cổng 8085).')
        ),
      if (!s.hasGpu)
        (
          Icons.memory_rounded,
          t('Không đọc được GPU. Card NVIDIA cần driver mới; card khác cần LibreHardwareMonitor như trên.')
        ),
    ];
    if (tips.isEmpty) return const [];
    return [
      const SizedBox(height: 12),
      for (final (icon, text) in tips)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: DeckColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text,
                    style: TextStyle(
                        color: DeckColors.muted, fontSize: 12, height: 1.45)),
              ),
            ],
          ),
        ),
    ];
  }

  // -------------------------------------------------------------- định dạng

  static String _pct(double? v) => v == null ? '—' : '${v.round()}%';

  static String _unit(double? v, String unit) =>
      v == null ? '—' : '${v.round()} $unit';

  static String _speed(double? bytesPerSecond) {
    final b = bytesPerSecond;
    if (b == null) return '—';
    if (b >= 1 << 20) return '${(b / (1 << 20)).toStringAsFixed(1)} MB/s';
    if (b >= 1 << 10) return '${(b / (1 << 10)).toStringAsFixed(0)} KB/s';
    return '${b.round()} B/s';
  }
}

// ---------------------------------------------------------------- thành phần

TextStyle get _label => TextStyle(
    color: DeckColors.muted,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5);

TextStyle _value(double size) => TextStyle(
    color: DeckColors.text,
    fontFamily: _display,
    fontSize: size,
    fontWeight: FontWeight.w700);

class _Center extends StatelessWidget {
  final String text;
  final bool busy;
  const _Center(this.text, {this.busy = false});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (busy) ...[
              const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(height: 12),
            ],
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: DeckColors.muted, fontSize: 13)),
          ]),
        ),
      );
}

/// Thẻ bo tròn: tiêu đề + chip ở trên, nội dung ở giữa, biểu đồ (nếu có)
/// tràn sát đáy thẻ.
class _Card extends StatelessWidget {
  final String title;
  final Widget? chip;
  final List<Widget> children;
  final Widget? background;
  final double backgroundHeight;

  const _Card({
    required this.title,
    required this.children,
    this.chip,
    this.background,
    this.backgroundHeight = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: DeckColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: DeckColors.line),
      ),
      child: Stack(children: [
        if (background != null)
          Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: backgroundHeight,
              child: background!),
        Padding(
          padding: EdgeInsets.fromLTRB(
              14, 12, 14, background == null ? 12 : backgroundHeight * 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(title, style: _label)),
                if (chip != null) chip!,
              ]),
              const SizedBox(height: 6),
              ...children,
            ],
          ),
        ),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  final Color color;
  final String text;
  const _Chip(this.color, this.text);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

/// Một số liệu: nhãn nhỏ ở trên, giá trị ở dưới.
class _Fact extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final Color? iconColor;
  const _Fact(this.label, this.value, {this.icon, this.iconColor});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: iconColor ?? DeckColors.muted),
              const SizedBox(width: 3),
            ],
            Flexible(child: Text(label, style: _label)),
          ]),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: _value(19)),
          ),
        ],
      );
}

/// Chữ số lớn tô chuyển màu.
class _GradientText extends StatelessWidget {
  final String text;
  final double size;
  final List<Color> colors;
  const _GradientText(this.text, {required this.size, required this.colors});

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(r),
        child: Text(text,
            maxLines: 1,
            style: TextStyle(
                fontFamily: _display,
                fontSize: size,
                fontWeight: FontWeight.w800,
                height: 1,
                letterSpacing: -2,
                color: Colors.white)),
      );
}

/// Thanh ngang bo tròn, tô chuyển màu.
class _Bar extends StatelessWidget {
  final double? fraction;
  final List<Color> colors;
  const _Bar(this.fraction, this.colors);

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: SizedBox(
          height: 8,
          child: Stack(children: [
            Container(color: DeckColors.tile),
            FractionallySizedBox(
              widthFactor: (fraction ?? 0).clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ]),
        ),
      );
}

/// Vòng đo tải (cung 270°), số phần trăm ở giữa.
class _Ring extends StatelessWidget {
  final double? value;
  final List<Color> colors;
  final String sub;
  const _Ring({required this.value, required this.colors, required this.sub});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 98,
        height: 98,
        child: CustomPaint(
          painter: _RingPainter(
              (value ?? 0).clamp(0, 100) / 100, colors, DeckColors.tile),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(value == null ? '—' : '${value!.round()}%',
                  style: _value(26).copyWith(fontWeight: FontWeight.w800)),
              Text(sub,
                  style: TextStyle(
                      color: DeckColors.muted,
                      fontSize: 10,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final List<Color> colors;
  final Color track;
  _RingPainter(this.fraction, this.colors, this.track);

  static const _sweep = 1.5 * math.pi; // 270°
  static const _start = 0.75 * math.pi; // từ góc dưới bên trái

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 9.0;
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, _start, _sweep, false, base);
    if (fraction <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: _start,
        endAngle: _start + _sweep,
        colors: colors,
        transform: const GradientRotation(0),
      ).createShader(rect);
    canvas.drawArc(rect, _start, _sweep * fraction, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.colors != colors || old.track != track;
}

/// Biểu đồ vùng 60 giây: đường kẻ + vùng tô mờ dần xuống đáy.
class _AreaChart extends StatelessWidget {
  final List<double?> values;
  final double min, max;
  final Color color;
  final double line;
  final bool fill;
  const _AreaChart({
    required this.values,
    required this.min,
    required this.max,
    required this.color,
    this.line = 2,
    this.fill = true,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.infinite,
        painter: _AreaPainter(values, min, max, color, line, fill),
      );
}

class _AreaPainter extends CustomPainter {
  final List<double?> values;
  final double min, max;
  final Color color;
  final double line;
  final bool fill;
  _AreaPainter(
      this.values, this.min, this.max, this.color, this.line, this.fill);

  @override
  void paint(Canvas canvas, Size size) {
    final pts = <Offset>[];
    const n = 60;
    final start = n - values.length;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) continue;
      final x = (start + i) / (n - 1) * size.width;
      final f = ((v - min) / (max - min)).clamp(0.0, 1.0);
      pts.add(Offset(x, size.height - f * (size.height - line)));
    }
    if (pts.length < 2) return;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    if (fill) {
      final area = Path.from(path)
        ..lineTo(pts.last.dx, size.height)
        ..lineTo(pts.first.dx, size.height)
        ..close();
      canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: 0.38),
                color.withValues(alpha: 0.0)
              ],
            ).createShader(Offset.zero & size));
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line
          ..strokeJoin = StrokeJoin.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_AreaPainter old) => true;
}

/// Tải từng luồng CPU: cột nhỏ bo góc.
class _CoreBars extends StatelessWidget {
  final List<int> cores;
  final Color color;
  const _CoreBars(this.cores, this.color);

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final c in cores)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: FractionallySizedBox(
                  heightFactor: (c.clamp(4, 100)) / 100,
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [color, color.withValues(alpha: 0.55)],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}
