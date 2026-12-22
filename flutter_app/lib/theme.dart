import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Một bộ màu đầy đủ cho một chủ đề.
class DeckPalette {
  /// Tên lưu trong cấu hình — đừng đổi.
  final String id;
  final Brightness brightness;
  final Color bg, surface, tile, tileDim, line, text, muted;
  final Color accent, live, warn, danger;

  /// Hai vệt sáng rất nhẹ ở góc nền. null: nền một màu (tiết kiệm pin OLED).
  final Color? glowA, glowB;

  /// Màu nhấn người dùng chọn được cho từng ô, theo thứ tự cố định.
  final List<Color> swatches;

  const DeckPalette({
    required this.id,
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.tile,
    required this.tileDim,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.live,
    required this.warn,
    required this.danger,
    this.glowA,
    this.glowB,
    required this.swatches,
  });

  bool get isDark => brightness == Brightness.dark;

  /// Các màu nhấn cho cả app (nút, công tắc, trang đang mở). Đậm hơn màu ô
  /// một chút để chữ trắng trên nút đọc được.
  List<Color> get accents => isDark ? _darkAccents : _lightAccents;

  static const _darkAccents = [
    Color(0xFF7F77DD), // tím
    Color(0xFF3F88D4), // xanh dương
    Color(0xFF239C79), // ngọc
    Color(0xFF6A9A2E), // lá
    Color(0xFFC47D12), // hổ phách
    Color(0xFFD9643F), // san hô
    Color(0xFFD0608F), // hồng
    Color(0xFF7C8496), // xám
  ];
  static const _lightAccents = [
    Color(0xFF5B50D6),
    Color(0xFF2468AD),
    Color(0xFF0B7A5E),
    Color(0xFF43801B),
    Color(0xFFA65F00),
    Color(0xFFB94A24),
    Color(0xFFB03A6E),
    Color(0xFF5F6675),
  ];

  /// Cùng chủ đề, đổi màu nhấn. [index] âm: màu nhấn riêng của chủ đề.
  DeckPalette withAccent(int index) => index < 0 || index >= accents.length
      ? this
      : _with(accent: accents[index]);

  DeckPalette _with({Color? accent}) => DeckPalette(
        id: id,
        brightness: brightness,
        bg: bg,
        surface: surface,
        tile: tile,
        tileDim: tileDim,
        line: line,
        text: text,
        muted: muted,
        accent: accent ?? this.accent,
        live: live,
        warn: warn,
        danger: danger,
        glowA: glowA,
        glowB: glowB,
        swatches: swatches,
      );

  /// Mọi chủ đề, theo thứ tự hiện trong màn hình chọn.
  static const all = [dark, oled, navy, plum, forest, light, cream];

  static DeckPalette byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => dark);

  /// Chủ đề tối "console": nền đá xám lạnh, một điểm nhấn tím, xanh cho
  /// trạng thái. Đây là màu gốc của app.
  static const dark = DeckPalette(
    id: 'dark',
    glowA: Color(0xFF2B2660),
    glowB: Color(0xFF0D3B3A),
    brightness: Brightness.dark,
    bg: Color(0xFF0F1218),
    surface: Color(0xFF1A1D24),
    tile: Color(0xFF232733),
    tileDim: Color(0xFF1E222C),
    line: Color(0xFF2F343F),
    text: Color(0xFFE8EAF0),
    muted: Color(0xFF8A90A0),
    accent: Color(0xFF7F77DD),
    live: Color(0xFF5DCAA5),
    warn: Color(0xFFEF9F27),
    danger: Color(0xFFE24B4A),
    swatches: _darkSwatches,
  );

  static const _darkSwatches = [
    Color(0xFFAFA9EC), // tím
    Color(0xFF85B7EB), // xanh dương
    Color(0xFF5DCAA5), // ngọc
    Color(0xFF97C459), // lá
    Color(0xFFEF9F27), // hổ phách
    Color(0xFFF0997B), // san hô
    Color(0xFFED93B1), // hồng
    Color(0xFFB4B2A9), // xám
  ];

  /// Nền đen tuyệt đối: màn hình OLED tắt hẳn điểm ảnh, đỡ pin và đỡ lưu ảnh
  /// khi để deck sáng cả ngày.
  static const oled = DeckPalette(
    id: 'oled',
    brightness: Brightness.dark,
    bg: Color(0xFF000000),
    surface: Color(0xFF121317),
    tile: Color(0xFF16181E),
    tileDim: Color(0xFF0C0D10),
    line: Color(0xFF272A31),
    text: Color(0xFFECEEF3),
    muted: Color(0xFF8B909C),
    accent: Color(0xFF7F77DD),
    live: Color(0xFF5DCAA5),
    warn: Color(0xFFEF9F27),
    danger: Color(0xFFE24B4A),
    swatches: _darkSwatches,
  );

  static const navy = DeckPalette(
    id: 'navy',
    brightness: Brightness.dark,
    bg: Color(0xFF081222),
    surface: Color(0xFF10203A),
    tile: Color(0xFF182B49),
    tileDim: Color(0xFF122139),
    line: Color(0xFF24395C),
    text: Color(0xFFE6EDF8),
    muted: Color(0xFF8C9DB9),
    accent: Color(0xFF3F88D4),
    live: Color(0xFF58CBB0),
    warn: Color(0xFFF0A63A),
    danger: Color(0xFFE8564F),
    glowA: Color(0xFF123C7A),
    glowB: Color(0xFF0C4A5C),
    swatches: _darkSwatches,
  );

  static const plum = DeckPalette(
    id: 'plum',
    brightness: Brightness.dark,
    bg: Color(0xFF150C1B),
    surface: Color(0xFF22162B),
    tile: Color(0xFF2E1F3A),
    tileDim: Color(0xFF241830),
    line: Color(0xFF3F2C4E),
    text: Color(0xFFF2E9F6),
    muted: Color(0xFFA592B1),
    accent: Color(0xFFD0608F),
    live: Color(0xFF5DCAA5),
    warn: Color(0xFFF0A63A),
    danger: Color(0xFFEA5455),
    glowA: Color(0xFF5A1F5E),
    glowB: Color(0xFF6B2540),
    swatches: _darkSwatches,
  );

  static const forest = DeckPalette(
    id: 'forest',
    brightness: Brightness.dark,
    bg: Color(0xFF0A1410),
    surface: Color(0xFF13211B),
    tile: Color(0xFF1C2E26),
    tileDim: Color(0xFF15241D),
    line: Color(0xFF294036),
    text: Color(0xFFE6F1EB),
    muted: Color(0xFF8CA398),
    accent: Color(0xFF239C79),
    live: Color(0xFF6BD39A),
    warn: Color(0xFFEFA733),
    danger: Color(0xFFE5554F),
    glowA: Color(0xFF14503A),
    glowB: Color(0xFF3B4A14),
    swatches: _darkSwatches,
  );

  /// Chủ đề sáng. Không chỉ đảo nền: tám màu ô của bản tối chỉ đạt khoảng
  /// 2,1:1 trên nền trắng, icon nhạt nhoà. Bộ màu dưới đây cùng tông nhưng
  /// đậm hơn — icon từ 3,4:1, chữ từ 4,9:1 trên ô trắng (đo theo WCAG).
  static const light = DeckPalette(
    id: 'light',
    glowA: Color(0xFFDCD8FA),
    glowB: Color(0xFFCDEBE4),
    brightness: Brightness.light,
    bg: Color(0xFFEEF1F6),
    surface: Color(0xFFFFFFFF),
    tile: Color(0xFFFFFFFF),
    tileDim: Color(0xFFF4F6F9),
    line: Color(0xFFDDE1E8),
    text: Color(0xFF1B1F29),
    muted: Color(0xFF5F6675),
    accent: Color(0xFF5B50D6),
    live: Color(0xFF0E7F5E),
    warn: Color(0xFFA65F00),
    danger: Color(0xFFC42F2F),
    swatches: _lightSwatches,
  );

  static const _lightSwatches = [
    Color(0xFF6E63DD), // tím
    Color(0xFF2F7BC4), // xanh dương
    Color(0xFF12937A), // ngọc
    Color(0xFF4E8F22), // lá
    Color(0xFFC27A00), // hổ phách
    Color(0xFFD05A33), // san hô
    Color(0xFFC7477F), // hồng
    Color(0xFF77756C), // xám
  ];

  static const cream = DeckPalette(
    id: 'cream',
    brightness: Brightness.light,
    bg: Color(0xFFF5EFE4),
    surface: Color(0xFFFFFBF3),
    tile: Color(0xFFFFFCF6),
    tileDim: Color(0xFFF8F2E7),
    line: Color(0xFFE3D9C6),
    text: Color(0xFF2B241A),
    muted: Color(0xFF6E6353),
    accent: Color(0xFFB94A24),
    live: Color(0xFF0E7F5E),
    warn: Color(0xFFA65F00),
    danger: Color(0xFFC42F2F),
    glowA: Color(0xFFF7D9BE),
    glowB: Color(0xFFE4E3BF),
    swatches: _lightSwatches,
  );
}

/// Màu đang dùng, theo chủ đề hiện tại. Mọi nơi trong app gọi
/// `DeckColors.xxx`; Store đổi chủ đề bằng [use] rồi dựng lại giao diện.
///
/// Là getter chứ không phải hằng, nên không đặt được trong biểu thức
/// `const` — đó là cái giá để đổi chủ đề lúc đang chạy.
class DeckColors {
  static DeckPalette _p = DeckPalette.dark;
  static DeckPalette get palette => _p;

  static void use(DeckPalette palette) => _p = palette;

  static bool get isDark => _p.brightness == Brightness.dark;

  static Color get bg => _p.bg;
  static Color get surface => _p.surface;
  static Color get tile => _p.tile;
  static Color get tileDim => _p.tileDim;
  static Color get line => _p.line;
  static Color get text => _p.text;
  static Color get muted => _p.muted;
  static Color get accent => _p.accent;
  static Color get live => _p.live;
  static Color get warn => _p.warn;
  static Color get danger => _p.danger;

  static List<Color> get swatches => _p.swatches;

  static Color swatch(int i) => swatches[i % swatches.length];
}

/// Kiểu vẽ ô, người dùng chọn trong màn hình Giao diện.
class TileLook {
  /// Phẳng: không đổ bóng, không chuyển màu.
  final bool flat;

  /// Luôn hiện tên ứng dụng dưới icon.
  final bool names;

  /// Trang đang có hình nền: ô hơi trong để hình lộ ra.
  final bool overWallpaper;

  const TileLook(
      {this.flat = false, this.names = true, this.overWallpaper = false});

  TileLook copyWith({bool? overWallpaper}) => TileLook(
      flat: flat,
      names: names,
      overWallpaper: overWallpaper ?? this.overWallpaper);
}

ThemeData buildDeckTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: DeckColors.accent,
    brightness: DeckColors.isDark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: DeckColors.accent,
    secondary: DeckColors.live,
    surface: DeckColors.surface,
    error: DeckColors.danger,
    onPrimary: Colors.white,
    onSurface: DeckColors.text,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: DeckColors.bg,
    // Bản web không có font hệ thống: Flutter tự tải Roboto từ Google, mạng
    // chập chờn là mất hết chữ. Đóng gói sẵn Roboto (đủ dấu tiếng Việt) cho
    // web; Android vẫn dùng Roboto của máy như trước.
    fontFamily: kIsWeb ? 'HeDeckRoboto' : 'Roboto',
    textTheme: TextTheme(
      titleMedium: TextStyle(color: DeckColors.text, fontWeight: FontWeight.w500),
      bodyMedium: TextStyle(color: DeckColors.text),
      bodySmall: TextStyle(color: DeckColors.muted, fontSize: 11),
      labelSmall: TextStyle(
        color: DeckColors.muted,
        fontSize: 11,
        fontFeatures: [const FontFeature.tabularFigures()],
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: DeckColors.tile,
      hintStyle: TextStyle(color: DeckColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: DeckColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: DeckColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: DeckColors.accent, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: DeckColors.accent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
  );
}
