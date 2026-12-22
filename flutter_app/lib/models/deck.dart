import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import '../l10n/l10n.dart';

/// Một ô có thể là: trống, mở ứng dụng, gõ macro, điều khiển media, chỉnh
/// âm lượng riêng của một ứng dụng, một "chế độ" mở/đóng nhiều app, thư mục
/// chứa ô con, mở trang web, gõ đoạn văn, lệnh hệ thống (mic, loa, độ sáng),
/// OBS, hẹn giờ, số liệu máy tính, hoặc lệnh của plugin trên máy tính.
///
/// Lưu theo tên nên thêm loại mới ở cuối không làm hỏng bố cục cũ.
enum TileKind {
  empty,
  app,
  macro,
  media,
  appVolume,
  scene,
  folder,
  url,
  text,
  system,
  obs,
  timer,
  stat,
  plugin;

  /// Cần HeDeck trên máy tính từ bản 12 (thư mục và hẹn giờ chạy ngay trên
  /// điện thoại nên không cần).
  bool get needsAgent12 =>
      this == url || this == text || this == system || this == obs ||
      this == stat || this == plugin;
}

/// Một bước của ô chế độ: mở hoặc đóng một ứng dụng.
class SceneStep {
  final String appId;
  final bool close;

  const SceneStep(this.appId, {this.close = false});

  Map<String, dynamic> toJson() => {'app_id': appId, 'close': close};

  factory SceneStep.fromJson(Map<String, dynamic> j) =>
      SceneStep(j['app_id'] as String? ?? '', close: j['close'] as bool? ?? false);
}

/// Một mặt của ô. Ô thường chỉ có mặt chính; ô hai trạng thái có thêm mặt phụ,
/// bấm một lần là lật qua lại giữa hai mặt.
class TileFace {
  final String label;

  /// Tên icon trong thư viện vector. Rỗng thì dùng icon của ứng dụng.
  final String icon;

  final int accent;
  final List<String> keys;
  final String? mediaAction;

  const TileFace({
    this.label = '',
    this.icon = '',
    this.accent = 0,
    this.keys = const [],
    this.mediaAction,
  });

  TileFace copyWith({
    String? label,
    String? icon,
    int? accent,
    List<String>? keys,
    String? mediaAction,
  }) =>
      TileFace(
        label: label ?? this.label,
        icon: icon ?? this.icon,
        accent: accent ?? this.accent,
        keys: keys ?? this.keys,
        mediaAction: mediaAction ?? this.mediaAction,
      );

  Map<String, dynamic> toJson() => {
        'label': label,
        'icon': icon,
        'accent': accent,
        'keys': keys,
        'mediaAction': mediaAction,
      };

  factory TileFace.fromJson(Map<String, dynamic> j) => TileFace(
        label: j['label'] as String? ?? '',
        icon: j['icon'] as String? ?? '',
        accent: j['accent'] as int? ?? 0,
        keys: (j['keys'] as List?)?.cast<String>() ?? const [],
        mediaAction: j['mediaAction'] as String?,
      );
}

class DeckTile {
  final TileKind kind;

  /// Ứng dụng gắn với ô: mở app, hoặc chỉnh âm lượng của chính app đó.
  final String? appId;

  /// Hành động âm lượng: up | down | mute.
  final String? volumeAction;

  /// Mặt chính và mặt phụ. Mặt phụ chỉ dùng khi [isToggle] bật.
  final TileFace front;
  final TileFace back;
  final bool isToggle;

  /// Các bước của ô chế độ, chạy lần lượt từ trên xuống.
  final List<SceneStep> steps;

  /// Thông số riêng của từng loại ô mới: url, text/enter, action (hệ thống,
  /// OBS, plugin), scene/source/input (OBS), seconds/mode (hẹn giờ), stat...
  final Map<String, dynamic> params;

  /// 1: ô thường. 2: ô rộng, chiếm cả ô bên phải (cùng hàng).
  final int span;

  /// Các ô con của ô thư mục (tối đa [DeckPage.maxSlots]).
  final List<DeckTile> children;

  const DeckTile({
    this.kind = TileKind.empty,
    this.appId,
    this.volumeAction,
    this.front = const TileFace(),
    this.back = const TileFace(),
    this.isToggle = false,
    this.steps = const [],
    this.params = const {},
    this.span = 1,
    this.children = const [],
  });

  static const empty = DeckTile();

  bool get isEmpty => kind == TileKind.empty;

  bool get isWide => span == 2 && !isEmpty;

  String param(String key, [String fallback = '']) {
    final v = params[key];
    return v == null ? fallback : '$v';
  }

  int intParam(String key, int fallback) =>
      (params[key] as num?)?.toInt() ?? fallback;

  /// Ô con thứ [i] của thư mục (luôn đủ [DeckPage.maxSlots] chỗ).
  DeckTile child(int i) => i < children.length ? children[i] : DeckTile.empty;

  DeckTile withChild(int i, DeckTile tile) {
    final next = List<DeckTile>.generate(DeckPage.maxSlots, child);
    next[i] = tile;
    return copyWith(children: next);
  }

  /// Mặt đang hiển thị, tuỳ trạng thái lật.
  TileFace face(bool flipped) => (isToggle && flipped) ? back : front;

  DeckTile copyWith({
    TileKind? kind,
    String? appId,
    String? volumeAction,
    TileFace? front,
    TileFace? back,
    bool? isToggle,
    List<SceneStep>? steps,
    Map<String, dynamic>? params,
    int? span,
    List<DeckTile>? children,
  }) =>
      DeckTile(
        kind: kind ?? this.kind,
        appId: appId ?? this.appId,
        volumeAction: volumeAction ?? this.volumeAction,
        front: front ?? this.front,
        back: back ?? this.back,
        isToggle: isToggle ?? this.isToggle,
        steps: steps ?? this.steps,
        params: params ?? this.params,
        span: span ?? this.span,
        children: children ?? this.children,
      );

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'appId': appId,
        'volumeAction': volumeAction,
        'front': front.toJson(),
        'back': back.toJson(),
        'isToggle': isToggle,
        if (steps.isNotEmpty) 'steps': steps.map((s) => s.toJson()).toList(),
        if (params.isNotEmpty) 'params': params,
        if (span != 1) 'span': span,
        if (children.any((c) => !c.isEmpty))
          'children': children.map((c) => c.toJson()).toList(),
      };

  factory DeckTile.fromJson(Map<String, dynamic> j) {
    // Bản cũ lưu label/keys/mediaAction/accent ngay ở cấp ngoài. Đọc lại cho
    // người đang dùng không mất bố cục đã dựng.
    final front = j['front'] != null
        ? TileFace.fromJson(j['front'] as Map<String, dynamic>)
        : TileFace(
            label: j['label'] as String? ?? '',
            accent: j['accent'] as int? ?? 0,
            keys: (j['keys'] as List?)?.cast<String>() ?? const [],
            mediaAction: j['mediaAction'] as String?,
          );

    return DeckTile(
      kind: TileKind.values.firstWhere(
        (k) => k.name == j['kind'],
        orElse: () => TileKind.empty,
      ),
      appId: j['appId'] as String?,
      volumeAction: j['volumeAction'] as String?,
      front: front,
      back: j['back'] != null
          ? TileFace.fromJson(j['back'] as Map<String, dynamic>)
          : const TileFace(),
      isToggle: j['isToggle'] as bool? ?? false,
      steps: (j['steps'] as List? ?? const [])
          .map((e) => SceneStep.fromJson(e as Map<String, dynamic>))
          .where((s) => s.appId.isNotEmpty)
          .toList(),
      params: (j['params'] as Map?)?.cast<String, dynamic>() ?? const {},
      span: (j['span'] as num?)?.toInt() == 2 ? 2 : 1,
      // Thư mục không lồng thư mục: bố cục lạ (sửa tay) cũng không đệ quy mãi.
      children: (j['children'] as List? ?? const [])
          .take(DeckPage.maxSlots)
          .map((e) => DeckTile.fromJson((e as Map).cast<String, dynamic>()))
          .map((c) => c.kind == TileKind.folder ? DeckTile.empty : c)
          .toList(),
    );
  }
}

/// Một trang chứa tối đa 15 ô. Bố cục 5x2 hiển thị 10 ô đầu, 5x3 hiển thị cả
/// 15. Ô ngoài phạm vi vẫn được giữ nguyên khi đổi bố cục.
class DeckPage {
  static const maxSlots = 15;

  final String name;
  final List<DeckTile> tiles;

  /// Tự nhảy sang trang này khi một trong các app này đang ở trước trên
  /// thiết bị, giống profile của Stream Deck.
  final List<String> autoApps;

  /// Tự nhảy sang trang này khi về màn hình desktop.
  final bool autoDesktop;

  /// Hình nền: rỗng (theo chủ đề), "g:tên" (dải màu có sẵn, xem
  /// widgets/wallpaper.dart) hoặc "img:mã" (ảnh người dùng chọn).
  final String wallpaper;

  /// Làm tối hình nền bao nhiêu phần trăm để chữ và ô nổi lên.
  final int wallDim;

  static const defaultWallDim = 40;

  DeckPage({
    required this.name,
    List<DeckTile>? tiles,
    this.autoApps = const [],
    this.autoDesktop = false,
    this.wallpaper = '',
    this.wallDim = defaultWallDim,
  }) : tiles = List<DeckTile>.generate(
          maxSlots,
          (i) => (tiles != null && i < tiles.length) ? tiles[i] : DeckTile.empty,
        );

  bool get hasAuto => autoApps.isNotEmpty || autoDesktop;

  DeckPage _copy(
          {String? name,
          List<DeckTile>? tiles,
          List<String>? autoApps,
          bool? autoDesktop,
          String? wallpaper,
          int? wallDim}) =>
      DeckPage(
        name: name ?? this.name,
        tiles: tiles ?? this.tiles,
        autoApps: autoApps ?? this.autoApps,
        autoDesktop: autoDesktop ?? this.autoDesktop,
        wallpaper: wallpaper ?? this.wallpaper,
        wallDim: wallDim ?? this.wallDim,
      );

  DeckPage rename(String newName) => _copy(name: newName);

  DeckPage withAuto(List<String> apps, bool desktop) =>
      _copy(autoApps: apps, autoDesktop: desktop);

  DeckPage withWallpaper(String wallpaper, int dim) =>
      _copy(wallpaper: wallpaper, wallDim: dim.clamp(0, 90));

  DeckPage withTile(int index, DeckTile tile) {
    final next = List<DeckTile>.from(tiles);
    next[index] = tile;
    return _copy(tiles: next);
  }

  /// Đổi chỗ hai ô (kéo-thả).
  DeckPage swap(int a, int b) {
    final next = List<DeckTile>.from(tiles);
    final x = next[a];
    next[a] = next[b];
    next[b] = x;
    return _copy(tiles: next);
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'tiles': tiles.map((t) => t.toJson()).toList(),
        if (autoApps.isNotEmpty) 'autoApps': autoApps,
        if (autoDesktop) 'autoDesktop': true,
        if (wallpaper.isNotEmpty) 'wallpaper': wallpaper,
        if (wallpaper.isNotEmpty) 'wallDim': wallDim,
      };

  factory DeckPage.fromJson(Map<String, dynamic> j) => DeckPage(
        name: j['name'] as String? ?? 'Trang',
        tiles: (j['tiles'] as List? ?? [])
            .map((e) => DeckTile.fromJson(e as Map<String, dynamic>))
            .toList(),
        autoApps: (j['autoApps'] as List? ?? const []).cast<String>(),
        autoDesktop: j['autoDesktop'] as bool? ?? false,
        wallpaper: j['wallpaper'] as String? ?? '',
        wallDim:
            ((j['wallDim'] as num?)?.toInt() ?? defaultWallDim).clamp(0, 90),
      );

  static List<DeckPage> starter() => [
        DeckPage(name: t('Làm việc')),
        DeckPage(name: t('Giải trí')),
      ];

  /// Chỗ trống đầu tiên trong phạm vi bố cục đang dùng, -1 nếu đã đầy.
  int firstEmptySlot(int capacity) =>
      firstOpenSlot(tiles, capacity < maxSlots ? capacity : maxSlots);
}

/// Chỗ trống đầu tiên mà người dùng nhìn thấy được: bỏ qua chỗ ngay sau một
/// ô rộng (ô rộng che chỗ đó), kẻo ô mới đặt vào bị giấu mất. -1 nếu hết chỗ.
int firstOpenSlot(List<DeckTile> tiles, int capacity) {
  for (var i = 0; i < capacity && i < tiles.length; i++) {
    if (tiles[i].isEmpty && !(i > 0 && tiles[i - 1].isWide)) return i;
  }
  return -1;
}

/// Mã ảnh trong một giá trị "img:mã" (icon của ô, hình nền trang). Null nếu
/// không phải ảnh người dùng chọn.
String? imageKeyOf(String value) =>
    value.startsWith('img:') ? value.substring(4) : null;

/// Mọi ảnh người dùng chọn mà bố cục đang dùng.
Set<String> imageKeysOf(Iterable<DeckPage> pages) {
  final out = <String>{};
  void add(String value) {
    final key = imageKeyOf(value);
    if (key != null) out.add(key);
  }

  void visit(DeckTile tile) {
    add(tile.front.icon);
    add(tile.back.icon);
    tile.children.forEach(visit);
  }

  for (final page in pages) {
    add(page.wallpaper);
    page.tiles.forEach(visit);
  }
  return out;
}

/// Ứng dụng có trên thiết bị, do agent gửi về.
class RemoteApp {
  final String id;
  final String name;
  final String exe;
  final Uint8List? icon;

  /// Mã của icon, theo nội dung. Icon chưa tải về thì có mã mà chưa có [icon].
  final String iconKey;

  /// Kích thước gốc thật của icon trên thiết bị, tính bằng pixel.
  final int iconNative;

  RemoteApp({
    required this.id,
    required this.name,
    required this.exe,
    this.icon,
    this.iconKey = '',
    this.iconNative = 0,
  });

  RemoteApp withIcon(Uint8List bytes) => RemoteApp(
        id: id,
        name: name,
        exe: exe,
        icon: bytes,
        iconKey: iconKey,
        iconNative: iconNative,
      );

  /// Bản gọn để cất trên điện thoại: lần sau mở app là có tên và icon ngay,
  /// chưa cần nối được máy tính.
  Map<String, dynamic> toCache() => {
        'id': id,
        'name': name,
        'exe': exe,
        'icon_key': iconKey,
        'icon_native': iconNative,
      };

  factory RemoteApp.fromJson(Map<String, dynamic> j) {
    final raw = j['icon'] as String?;
    return RemoteApp(
      id: j['id'] as String,
      name: j['name'] as String,
      exe: j['exe'] as String? ?? '',
      icon: (raw == null || raw.isEmpty) ? null : base64Decode(raw),
      iconKey: j['icon_key'] as String? ?? iconKeyOf(raw),
      iconNative: j['icon_native'] as int? ?? 0,
    );
  }
}

/// Mã icon tự tính cho agent bản cũ (gửi thẳng icon, không gửi mã). Chỉ cần
/// ổn định và khó trùng giữa vài trăm icon.
String iconKeyOf(String? base64) {
  if (base64 == null || base64.isEmpty) return '';
  // Giữ trong 30 bit để bản web (số nguyên 53 bit) tính ra cùng kết quả.
  var a = 17, b = 31;
  for (var i = 0; i < base64.length; i++) {
    final c = base64.codeUnitAt(i);
    a = (a * 33 + c) & 0x3FFFFFFF;
    b = (b * 131 + c) & 0x3FFFFFFF;
  }
  return 'x${base64.length}-$a-$b';
}

/// Một cửa sổ của app trên thiết bị. Agent chỉ gửi danh sách này khi app có
/// từ hai cửa sổ trở lên — lúc đó ô mới hiện số 1, 2, 3...
class RemoteWindow {
  final int hwnd;
  final String title;

  /// Đang là cửa sổ ở trước nhất trên thiết bị.
  final bool active;

  const RemoteWindow(this.hwnd, this.title, {this.active = false});

  @override
  bool operator ==(Object other) =>
      other is RemoteWindow &&
      other.hwnd == hwnd &&
      other.title == title &&
      other.active == active;

  @override
  int get hashCode => Object.hash(hwnd, title, active);

  factory RemoteWindow.fromJson(Map<String, dynamic> j) => RemoteWindow(
        (j['h'] as num).toInt(),
        j['t'] as String? ?? '',
        active: j['a'] as bool? ?? false,
      );
}

class AppStatus {
  final bool running;
  final int windows;

  /// Âm lượng riêng của app, 0..1. Âm nghĩa là chưa biết.
  final double volume;
  final bool muted;

  /// Từng cửa sổ, theo thứ tự mở. Rỗng khi app chỉ có một cửa sổ.
  final List<RemoteWindow> wins;

  const AppStatus({
    this.running = false,
    this.windows = 0,
    this.volume = -1,
    this.muted = false,
    this.wins = const [],
  });

  // So theo nội dung: máy tính báo lại y như cũ thì ô không phải vẽ lại.
  @override
  bool operator ==(Object other) =>
      other is AppStatus &&
      other.running == running &&
      other.windows == windows &&
      other.volume == volume &&
      other.muted == muted &&
      listEquals(other.wins, wins);

  @override
  int get hashCode =>
      Object.hash(running, windows, volume, muted, Object.hashAll(wins));
}

/// Chương trình đang mở trên thiết bị, cho mục "Thêm từ cửa sổ đang mở".
class RunningProgram {
  /// Mã ngắn do agent cấp. Gửi lại mã này để thêm, không bao giờ gửi đường
  /// dẫn — đường dẫn chỉ nằm trên thiết bị.
  final String token;
  final String name;
  final String exe;
  final int windows;
  final String title;

  /// Đã có trong danh sách ứng dụng thì là id của nó.
  final String? appId;
  final Uint8List? icon;
  final String iconKey;
  final int iconNative;

  RunningProgram({
    required this.token,
    required this.name,
    required this.exe,
    this.windows = 1,
    this.title = '',
    this.appId,
    this.icon,
    this.iconKey = '',
    this.iconNative = 0,
  });

  factory RunningProgram.fromJson(Map<String, dynamic> j) {
    final raw = j['icon'] as String?;
    return RunningProgram(
      token: j['token'] as String,
      name: j['name'] as String? ?? '',
      exe: j['exe'] as String? ?? '',
      windows: (j['windows'] as num?)?.toInt() ?? 1,
      title: j['title'] as String? ?? '',
      appId: j['app_id'] as String?,
      icon: (raw == null || raw.isEmpty) ? null : base64Decode(raw),
      iconKey: iconKeyOf(raw),
      iconNative: (j['icon_native'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Nhãn tiếng Việt cho các hành động media.
Map<String, String> get mediaLabels => {
  'playpause': t('Phát / Tạm dừng'),
  'next': t('Bài kế'),
  'prev': t('Bài trước'),
  'stop': t('Dừng'),
  'volup': t('Tăng âm lượng'),
  'voldown': t('Giảm âm lượng'),
  'mute': t('Tắt tiếng'),
};

/// Nhãn cho hành động âm lượng riêng từng app.
Map<String, String> get appVolumeLabels => {
  'up': t('Tăng âm lượng app'),
  'down': t('Giảm âm lượng app'),
  'mute': t('Tắt tiếng app'),
};

/// Vị trí một ô trên lưới: cột, hàng và số cột nó chiếm.
class GridCell {
  final int slot, col, row, span;
  const GridCell(this.slot, this.col, this.row, this.span);

  @override
  String toString() => 'GridCell($slot @ $col,$row ×$span)';
}

/// Xếp [capacity] ô theo thứ tự đọc vào lưới [cols] cột. Ô rộng chiếm thêm ô
/// ngay bên phải nếu còn cùng hàng; ô bị che không hiện (nhưng vẫn giữ trong
/// bố cục — bỏ ô rộng là hiện lại).
List<GridCell> deckCells(List<DeckTile> tiles, int capacity, int cols) {
  final out = <GridCell>[];
  var covered = -1;
  for (var slot = 0; slot < capacity; slot++) {
    if (slot == covered) continue;
    final tile = slot < tiles.length ? tiles[slot] : DeckTile.empty;
    final col = slot % cols;
    final wide = tile.isWide && col < cols - 1 && slot + 1 < capacity;
    if (wide) covered = slot + 1;
    out.add(GridCell(slot, col, slot ~/ cols, wide ? 2 : 1));
  }
  return out;
}

/// Tệp bố cục (.hedeck, hoặc chuỗi JSON chép qua lại): {pages, rows}.
Map<String, dynamic> layoutExport(List<DeckPage> pages, int rows) => {
      'hedeck_layout': 1,
      'pages': pages.map((p) => p.toJson()).toList(),
      'rows': rows,
    };

/// Đọc tệp bố cục. null nếu không phải bố cục HeDeck hợp lệ.
(List<DeckPage>, int?)? layoutImport(Object? data) {
  if (data is! Map) return null;
  final raw = data['pages'];
  if (raw is! List || raw.isEmpty || raw.length > 50) return null;
  try {
    final pages = [
      for (final p in raw) DeckPage.fromJson((p as Map).cast<String, dynamic>())
    ];
    final r = (data['rows'] as num?)?.toInt();
    return (pages, r == 2 || r == 3 ? r : null);
  } catch (_) {
    return null;
  }
}
