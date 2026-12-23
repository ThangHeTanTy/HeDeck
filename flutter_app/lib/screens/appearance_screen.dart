import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../services/deck_connection.dart';
import '../services/display_mode.dart';
import '../services/platform/blob_store_io.dart'
    if (dart.library.js_interop) '../services/platform/blob_store_web.dart';
import '../services/store.dart';
import '../services/tile_actions.dart';
import '../theme.dart';
import '../widgets/custom_image.dart';
import '../widgets/deck_tile_view.dart';
import '../widgets/live_tile.dart';
import '../widgets/wallpaper.dart';

/// Tên hiện của từng chủ đề.
String themeName(String id) => switch (id) {
      'oled' => t('Đen tuyền'),
      'navy' => t('Xanh đêm'),
      'plum' => t('Tím mận'),
      'forest' => t('Rừng đêm'),
      'light' => t('Sáng'),
      'cream' => t('Kem ấm'),
      _ => t('Đá xám'),
    };

/// Chọn chủ đề, màu nhấn, kiểu ô và hình nền. Nền của chính màn hình này là
/// nền của trang đang chỉnh, nên đổi gì thấy ngay.
class AppearanceScreen extends StatefulWidget {
  final int pageIndex;
  const AppearanceScreen({super.key, required this.pageIndex});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  /// Đang kéo thanh làm tối: chưa ghi xuống máy cho tới lúc thả tay.
  int? _dimDrag;
  bool _picking = false;

  Future<void> _pickPhoto(Store store, int index, int dim) async {
    // Trình duyệt chỉ cho mở trình chọn ảnh ngay trong cú chạm: đừng chờ gì
    // trước dòng này.
    final picking = pickImage(maxSide: 1600);
    final images = context.read<DeckConnection>().images;
    // Trình duyệt cũ không báo khi người dùng bỏ qua: đừng treo chữ "Đang mở".
    if (!kIsWeb) setState(() => _picking = true);
    try {
      final bytes = await picking;
      if (bytes != null) {
        final key = await images.add(bytes);
        await store.setWallpaper(index, 'img:$key', dim);
        await images.prune(store.allImageKeys);
      }
    } catch (e) {
      debugPrint('HeDeck: không lấy được ảnh ($e)');
      if (mounted) showDeckSnack(context, t('Không mở được ảnh này'));
    }
    if (mounted) setState(() => _picking = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final index = widget.pageIndex.clamp(0, store.pages.length - 1);
    final page = store.pages[index];
    final dim = _dimDrag ?? page.wallDim;

    return Scaffold(
      backgroundColor: DeckColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          DeckBackground(wallpaper: page.wallpaper, dim: dim),
          SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: 50,
                  child: Row(
                    children: [
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: t('Quay lại'),
                        icon: Icon(Icons.arrow_back_rounded,
                            color: DeckColors.text),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      Text(t('Giao diện'),
                          style: TextStyle(
                              color: DeckColors.text,
                              fontSize: 16,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                    children: [
                      _preview(store, index),
                      _card(t('Chủ đề'), [_themes(store)]),
                      _card(t('Màu nhấn'), [_accents(store)]),
                      _card(t('Ô'), _tileOptions(store)),
                      _card(t('Hình nền trang "{0}"', [page.name]),
                          _wallpaper(store, index, page, dim)),
                      if (!kIsWeb) _card(t('Độ mượt'), [_refresh(store)]),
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

  /// Vài ô đầu của trang, vẽ y như ngoài deck.
  Widget _preview(Store store, int index) {
    final page = store.pages[index];
    final slots = [
      for (var i = 0; i < page.tiles.length; i++)
        if (!page.tiles[i].isEmpty && page.tiles[i].span == 1) i
    ].take(4).toList();
    if (slots.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: IgnorePointer(
        child: SizedBox(
          height: 96,
          child: Row(
            children: [
              for (final slot in slots) ...[
                if (slot != slots.first) const SizedBox(width: 10),
                Expanded(
                  child: LiveTile(
                    tile: page.tiles[slot],
                    liveKey: '$index:$slot',
                    builder: (context, s) => DeckTileView(
                      tile: page.tiles[slot],
                      app: s.app,
                      status: s.status,
                      live: s.live,
                      flipped: store.isFlipped(index, slot),
                      look: store.look
                          .copyWith(overWallpaper: page.wallpaper.isNotEmpty),
                      onTap: () {},
                      onEdit: () {},
                      onForceClose: () {},
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(String title, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: DeckColors.surface.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: DeckColors.line, width: 0.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: DeckColors.muted, fontSize: 12)),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  // ---------------------------------------------------------------- chủ đề

  Widget _themes(Store store) => SizedBox(
        height: 88,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: DeckPalette.all.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final p = DeckPalette.all[i];
            return _choice(
              label: themeName(p.id),
              on: p.id == store.themeId,
              onTap: () => store.setTheme(id: p.id),
              child: _miniDeck(p.withAccent(store.accent)),
            );
          },
        ),
      );

  /// Hình thu nhỏ của một chủ đề: nền, vài ô, một ô đang bật.
  Widget _miniDeck(DeckPalette p) {
    Widget tile(Color c, {bool lit = false}) => Expanded(
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(c.withValues(alpha: 0.35), p.tile),
                  p.tile,
                ],
              ),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                  color: lit ? c : p.line.withValues(alpha: 0.7),
                  width: lit ? 1.2 : 0.6),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, 0.55, 1],
          colors: [p.glowA ?? p.bg, p.bg, p.glowB ?? p.bg],
        ),
      ),
      child: Column(
        children: [
          Expanded(
              child: Row(children: [
            tile(p.swatches[0]),
            tile(p.live, lit: true),
            tile(p.swatches[4]),
          ])),
          const SizedBox(height: 3),
          Row(children: [
            Container(
                width: 16,
                height: 4,
                margin: const EdgeInsets.only(left: 2),
                decoration: BoxDecoration(
                    color: p.accent, borderRadius: BorderRadius.circular(2))),
            for (var i = 0; i < 2; i++)
              Container(
                  width: 4,
                  height: 4,
                  margin: const EdgeInsets.only(left: 3),
                  decoration: BoxDecoration(
                      color: p.line, borderRadius: BorderRadius.circular(2))),
          ]),
        ],
      ),
    );
  }

  /// Một lựa chọn dạng thẻ hình có tên bên dưới.
  Widget _choice({
    required String label,
    required bool on,
    required VoidCallback onTap,
    required Widget child,
  }) =>
      GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 96,
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: 96,
                  clipBehavior: Clip.antiAlias,
                  decoration:
                      BoxDecoration(borderRadius: BorderRadius.circular(12)),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: on ? DeckColors.accent : DeckColors.line,
                        width: on ? 2.5 : 1),
                  ),
                  child: child,
                ),
              ),
              const SizedBox(height: 5),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: on ? DeckColors.text : DeckColors.muted,
                      fontSize: 11.5,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
            ],
          ),
        ),
      );

  Widget _accents(Store store) {
    final base = DeckPalette.byId(store.themeId);
    Widget dot(int i, Color color, {IconData? icon, String? tip}) {
      final on = store.accent == i;
      return Tooltip(
        message: tip ?? '',
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            store.setTheme(accent: i);
          },
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                  color: on ? DeckColors.text : Colors.transparent, width: 2.5),
            ),
            child: on || icon != null
                ? Icon(on ? Icons.check_rounded : icon,
                    size: 17, color: Colors.white)
                : null,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        dot(-1, base.accent,
            icon: Icons.auto_awesome_rounded, tip: t('Theo chủ đề')),
        for (var i = 0; i < base.accents.length; i++) dot(i, base.accents[i]),
      ],
    );
  }

  // -------------------------------------------------------------------- ô

  List<Widget> _tileOptions(Store store) {
    final look = store.look;
    Widget option(bool flat, IconData icon, String label) {
      final on = look.flat == flat;
      return Expanded(
        child: GestureDetector(
          onTap: () => store.setLook(TileLook(flat: flat, names: look.names)),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: on ? DeckColors.tile : DeckColors.tileDim,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: on ? DeckColors.accent : DeckColors.line,
                  width: on ? 1.6 : 0.8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    size: 18, color: on ? DeckColors.text : DeckColors.muted),
                const SizedBox(width: 8),
                Text(label,
                    style: TextStyle(
                        color: on ? DeckColors.text : DeckColors.muted,
                        fontSize: 14)),
              ],
            ),
          ),
        ),
      );
    }

    return [
      Row(children: [
        option(false, Icons.layers_rounded, t('Nổi khối')),
        const SizedBox(width: 10),
        option(true, Icons.crop_square_rounded, t('Phẳng')),
      ]),
      _switch(
        t('Luôn hiện tên ứng dụng'),
        t('Tắt thì ô chỉ còn icon, trừ khi bạn tự đặt tên'),
        look.names,
        (v) => store.setLook(TileLook(flat: look.flat, names: v)),
      ),
    ];
  }

  Widget _switch(String title, String subtitle, bool value,
          ValueChanged<bool> onChanged) =>
      Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title,
              style: TextStyle(color: DeckColors.text, fontSize: 14)),
          subtitle: Text(subtitle,
              style: TextStyle(color: DeckColors.muted, fontSize: 11)),
          value: value,
          onChanged: onChanged,
        ),
      );

  // ------------------------------------------------------------- hình nền

  List<Widget> _wallpaper(Store store, int index, DeckPage page, int dim) {
    final image = imageKeyOf(page.wallpaper);
    void set(String w) => store.setWallpaper(index, w, dim);
    return [
      SizedBox(
        height: 88,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final w in [
              _choice(
                label: t('Theo chủ đề'),
                on: page.wallpaper.isEmpty,
                onTap: () => set(''),
                child: const DeckBackground(),
              ),
              _choice(
                label: _picking
                    ? t('Đang mở…')
                    : image == null
                        ? t('Ảnh của bạn')
                        : t('Đổi ảnh khác'),
                on: image != null,
                onTap: () => _pickPhoto(store, index, dim),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: DeckColors.tile),
                    if (image != null) CustomImage(image, fit: BoxFit.cover),
                    Center(
                      child: Icon(Icons.add_photo_alternate_rounded,
                          size: 24,
                          color:
                              image == null ? DeckColors.muted : Colors.white),
                    ),
                  ],
                ),
              ),
              for (final (id, name, _) in Wallpapers.presets)
                _choice(
                  label: t(name),
                  on: page.wallpaper == 'g:$id',
                  onTap: () => set('g:$id'),
                  child: DeckBackground(wallpaper: 'g:$id', dim: 0),
                ),
            ])
              Padding(padding: const EdgeInsets.only(right: 10), child: w),
          ],
        ),
      ),
      if (page.wallpaper.isNotEmpty) ...[
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(Icons.brightness_6_rounded, size: 18, color: DeckColors.muted),
            const SizedBox(width: 8),
            Text(t('Làm dịu hình nền'),
                style: TextStyle(color: DeckColors.text, fontSize: 13)),
            Expanded(
              child: Slider(
                value: dim.toDouble(),
                max: 90,
                divisions: 18,
                onChanged: (v) => setState(() => _dimDrag = v.round()),
                onChangeEnd: (v) async {
                  await store.setWallpaper(index, page.wallpaper, v.round());
                  if (mounted) setState(() => _dimDrag = null);
                },
              ),
            ),
          ],
        ),
      ],
      if (store.pages.length > 1)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              await store.setWallpaper(null, page.wallpaper, dim);
              if (mounted) {
                showDeckSnack(context, t('Mọi trang đã dùng hình nền này'));
              }
            },
            icon: const Icon(Icons.copy_all_rounded, size: 18),
            label: Text(t('Dùng cho mọi trang')),
          ),
        ),
    ];
  }

  Widget _refresh(Store store) => _switch(
        t('Chạy 90/120 Hz nếu màn hình có'),
        t('Vuốt và chuyển động mượt hơn, tốn pin hơn một chút. Màn hình chờ '
            'luôn chạy tốc độ thường.'),
        store.highRefresh,
        (v) async {
          await store.setHighRefresh(v);
          final hz = await setHighRefresh(v);
          if (!mounted || !v) return;
          showDeckSnack(
              context,
              hz > 61
                  ? t('Đã xin màn hình chạy {0} Hz', [hz.round()])
                  : t('Màn hình điện thoại này chỉ có 60 Hz'));
        },
      );
}
