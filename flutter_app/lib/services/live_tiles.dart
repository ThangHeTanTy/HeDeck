import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../models/perf.dart';
import '../theme.dart';
import 'deck_connection.dart';

/// Những gì một ô "sống" hiện thêm ngoài icon và tên: số đo, đồng hồ, ảnh
/// bìa, trạng thái bật/tắt thật trên máy tính.
class LiveFace {
  /// Chữ lớn thay cho icon: "64°", "12:34", "238".
  final String? big;

  /// Chữ nhỏ dưới ô, thay cho tên khi có.
  final String? caption;

  /// Đang bật thật (mic tắt, đang LIVE, đúng cảnh OBS...): viền và nền theo
  /// [color].
  final bool active;
  final Color? color;

  /// Icon thay cho icon mặc định (mic → mic gạch, mặt trăng ↔ mặt trời).
  final IconData? icon;

  /// Ảnh phủ cả ô (ảnh bìa bài đang phát).
  final Uint8List? image;

  /// Thanh tiến độ mỏng ở đáy ô (độ sáng), 0..1.
  final double? progress;

  /// Vòng cung quanh [big] (nhiệt độ, tải, thời gian còn lại), 0..1.
  final double? gauge;

  /// Vài chục số đo gần nhất, vẽ thành đường nhỏ.
  final List<double>? history;

  /// Tên bài và ca sĩ, cho ô nhạc rộng.
  final String? title;
  final String? subtitle;

  /// Mờ đi: chưa có dữ liệu (OBS chưa mở, máy tính cũ...).
  final bool dim;

  const LiveFace({
    this.big,
    this.caption,
    this.active = false,
    this.color,
    this.icon,
    this.image,
    this.progress,
    this.gauge,
    this.history,
    this.title,
    this.subtitle,
    this.dim = false,
  });
}

/// Một đồng hồ hẹn giờ / Pomodoro. Chạy ngay trên điện thoại.
class TimerRun {
  final int total;
  final bool pomodoro;

  /// 0: đang làm (hoặc đếm ngược thường), 1: nghỉ (Pomodoro).
  int phase = 0;
  int rounds = 0;
  DateTime? endAt;
  int remaining;
  bool done = false;

  TimerRun(this.total, this.pomodoro) : remaining = total;

  bool get running => endAt != null;

  int get phaseTotal => pomodoro && phase == 1 ? breakSeconds : total;

  static const breakSeconds = 5 * 60;

  int left(DateTime now) =>
      running ? endAt!.difference(now).inSeconds.clamp(0, 1 << 30) : remaining;
}

/// Đồng hồ của các ô hẹn giờ. Riêng một ChangeNotifier, tích mỗi giây khi
/// có đồng hồ đang chạy — không bắt cả màn hình dựng lại khi không cần.
class TileTimers extends ChangeNotifier {
  final Map<String, TimerRun> _runs = {};
  Timer? _tick;

  /// Báo người dùng khi hết giờ (màn hình đang mở hiện snackbar).
  void Function(String message)? onAlarm;

  TimerRun? of(String key) => _runs[key];

  /// Chạm ô: chạy ↔ tạm dừng; đã xong thì đặt lại và chạy lượt mới.
  void tap(String key, DeckTile tile) {
    final total = tile.intParam('seconds', 1500).clamp(1, 36000);
    final pomodoro = tile.param('mode') == 'pomodoro';
    var run = _runs[key];
    if (run == null || run.total != total || run.pomodoro != pomodoro) {
      run = _runs[key] = TimerRun(total, pomodoro);
    }
    final now = DateTime.now();
    if (run.done) {
      run
        ..done = false
        ..phase = 0
        ..remaining = run.total;
    }
    if (run.running) {
      run
        ..remaining = run.left(now)
        ..endAt = null;
    } else {
      run.endAt = now.add(Duration(seconds: run.remaining));
    }
    _ensureTick();
    notifyListeners();
  }

  /// Giữ ô đang dừng: về lại từ đầu.
  bool reset(String key) {
    final run = _runs.remove(key);
    if (run == null) return false;
    notifyListeners();
    return true;
  }

  void _ensureTick() {
    final any = _runs.values.any((r) => r.running);
    if (any && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    } else if (!any) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _onTick() {
    final now = DateTime.now();
    for (final run in _runs.values) {
      if (!run.running || run.left(now) > 0) continue;
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      if (run.pomodoro) {
        // Hết giờ làm → nghỉ 5 phút; hết nghỉ → vào lượt làm mới.
        if (run.phase == 0) run.rounds++;
        run.phase = 1 - run.phase;
        run.remaining = run.phaseTotal;
        run.endAt = now.add(Duration(seconds: run.remaining));
        onAlarm?.call(run.phase == 1
            ? t('Hết giờ làm — nghỉ 5 phút nhé')
            : t('Hết giờ nghỉ — vào lượt mới'));
      } else {
        run
          ..endAt = null
          ..remaining = 0
          ..done = true;
        onAlarm?.call(t('Hết giờ!'));
      }
    }
    _ensureTick();
    notifyListeners();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}

String clock(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// Tên các số liệu cho ô số liệu.
Map<String, String> get statLabels => {
      'cpuTemp': t('Nhiệt độ CPU'),
      'gpuTemp': t('Nhiệt độ GPU'),
      'fps': 'FPS',
      'cpuLoad': t('Tải CPU'),
      'gpuLoad': t('Tải GPU'),
      'ram': 'RAM',
    };

Map<String, String> get systemLabels => {
      'mic': t('Bật / tắt mic'),
      'audio_out': t('Đổi loa ↔ tai nghe'),
      'brightness_up': t('Tăng độ sáng màn hình'),
      'brightness_down': t('Giảm độ sáng màn hình'),
      'dark_mode': t('Chủ đề sáng / tối của Windows'),
    };

Map<String, String> get obsLabels => {
      'scene': t('Đổi cảnh'),
      'source': t('Ẩn / hiện nguồn'),
      'mute': t('Tắt tiếng nguồn âm thanh'),
      'stream': t('Bắt đầu / dừng phát'),
      'record': t('Bắt đầu / dừng ghi'),
    };

String? statValue(String stat, PerfSample? p) {
  if (p == null) return null;
  String deg(double? v) => v == null ? '—' : '${v.round()}°';
  String pct(double? v) => v == null ? '—' : '${v.round()}%';
  return switch (stat) {
    'cpuTemp' => deg(p.cpuTemp),
    'gpuTemp' => deg(p.gpuTemp),
    'fps' => p.fps == null ? '—' : '${p.fps!.round()}',
    'cpuLoad' => pct(p.cpuLoad),
    'gpuLoad' => pct(p.gpuLoad),
    'ram' => pct(p.ramPercent),
    _ => null,
  };
}

/// Phần trăm của vòng đo: độ C tính trên 100°, tải và RAM là phần trăm sẵn.
/// FPS không có mức tối đa nên không có vòng.
double? statGauge(String stat, PerfSample? p) {
  final v = switch (stat) {
    'cpuTemp' => p?.cpuTemp,
    'gpuTemp' => p?.gpuTemp,
    'cpuLoad' => p?.cpuLoad,
    'gpuLoad' => p?.gpuLoad,
    'ram' => p?.ramPercent,
    _ => null,
  };
  return v == null ? null : (v / 100).clamp(0.0, 1.0);
}

/// Màu cảnh báo. Nhiệt độ: xanh < 70°, vàng < 85°, đỏ từ 85°. Tải và RAM: chỉ
/// đổi màu khi gần hết (vàng từ 90%), bình thường theo màu của ô.
Color? statColor(String stat, PerfSample? p) {
  final load = switch (stat) {
    'cpuLoad' => p?.cpuLoad,
    'gpuLoad' => p?.gpuLoad,
    'ram' => p?.ramPercent,
    _ => null,
  };
  if (load != null) return load >= 90 ? DeckColors.warn : null;
  final v = switch (stat) {
    'cpuTemp' => p?.cpuTemp,
    'gpuTemp' => p?.gpuTemp,
    _ => null,
  };
  if (v == null) return null;
  if (v >= 85) return DeckColors.danger;
  if (v >= 70) return DeckColors.warn;
  return DeckColors.live;
}

/// Mặt "sống" của một ô, hoặc null nếu ô này hiện như thường.
LiveFace? liveFaceOf(
  DeckTile tile, {
  required String key,
  required DeckConnection conn,
  required TileTimers timers,
}) {
  switch (tile.kind) {
    case TileKind.media:
      if (tile.front.mediaAction != 'playpause') return null;
      final np = conn.nowPlaying.value;
      if (np == null || !np.hasTrack) return null;
      return LiveFace(
        image: np.art,
        caption: np.artist.isEmpty ? np.title : '${np.title} · ${np.artist}',
        title: np.title,
        subtitle: np.artist,
        active: np.playing,
        color: DeckColors.live,
        icon: np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      );

    case TileKind.system:
      final st = conn.system.value;
      if (st == null) return null;
      switch (tile.param('action')) {
        case 'mic':
          final muted = st.micMuted;
          if (muted == null) return null;
          return LiveFace(
            active: muted,
            color: DeckColors.danger,
            icon: muted ? Icons.mic_off_rounded : Icons.mic_rounded,
            caption: muted ? t('Mic đang tắt') : t('Mic đang bật'),
          );
        case 'audio_out':
          final name = st.currentOutput;
          return name.isEmpty ? null : LiveFace(caption: name);
        case 'brightness_up':
        case 'brightness_down':
          final b = st.brightness;
          return b == null
              ? null
              : LiveFace(caption: t('Độ sáng {0}%', [b]), progress: b / 100);
        case 'dark_mode':
          final dark = st.dark;
          if (dark == null) return null;
          return LiveFace(
            icon: dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
            caption: dark ? t('Đang tối') : t('Đang sáng'),
          );
      }
      return null;

    case TileKind.obs:
      final o = conn.obs.value;
      if (o == null) return null;
      if (!o.connected) {
        return LiveFace(dim: true, caption: t('OBS chưa kết nối'));
      }
      switch (tile.param('action')) {
        case 'stream':
          return o.streaming
              ? LiveFace(
                  active: true,
                  color: DeckColors.danger,
                  caption: 'LIVE ${clock(o.streamTime)}')
              : null;
        case 'record':
          return o.recording
              ? LiveFace(
                  active: true,
                  color: DeckColors.danger,
                  caption: 'REC ${clock(o.recordTime)}')
              : null;
        case 'scene':
          final on = o.scene == tile.param('scene');
          return LiveFace(active: on, color: DeckColors.live);
        case 'mute':
          final muted = o.inputs[tile.param('input')];
          if (muted == null) return null;
          return LiveFace(
            active: muted,
            color: DeckColors.danger,
            icon: muted ? Icons.mic_off_rounded : null,
          );
        case 'source':
          final on = o.items['${tile.param('scene')}|${tile.param('source')}'];
          if (on == null) return null;
          return LiveFace(
            active: on,
            color: DeckColors.live,
            icon: on ? null : Icons.visibility_off_rounded,
          );
      }
      return null;

    case TileKind.stat:
      final stat = tile.param('stat', 'cpuTemp');
      final v = statValue(stat, conn.perf);
      return LiveFace(
        big: v ?? '—',
        dim: v == null,
        gauge: stat == 'fps' ? null : statGauge(stat, conn.perf) ?? 0,
        history: conn.perfHistory[stat],
        color: statColor(stat, conn.perf),
        caption: tile.front.label.isEmpty ? statLabels[stat] : null,
      );

    case TileKind.timer:
      final run = timers.of(key);
      final total = tile.intParam('seconds', 1500);
      if (run == null) return LiveFace(big: clock(total), gauge: 1);
      final left = run.left(DateTime.now());
      final phaseName = run.pomodoro
          ? (run.phase == 1 ? t('Nghỉ') : t('Làm · lượt {0}', [run.rounds + 1]))
          : null;
      return LiveFace(
        big: run.done ? t('Xong') : clock(left),
        active: run.running || run.done,
        color: run.done
            ? DeckColors.danger
            : (run.phase == 1 ? DeckColors.live : DeckColors.accent),
        caption: run.running
            ? phaseName
            : (run.done ? t('Chạm để chạy lại') : t('Tạm dừng · giữ để đặt lại')),
        gauge: run.done ? 1 : left / run.phaseTotal,
      );

    case TileKind.plugin:
      final st =
          conn.pluginStates.value['${tile.param('plugin')}|${tile.param('action')}'];
      if (st == null) return null;
      return LiveFace(
        caption: st.label.isEmpty ? null : st.label,
        active: st.active,
        color: DeckColors.live,
      );

    default:
      return null;
  }
}
