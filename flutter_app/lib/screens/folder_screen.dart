import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../services/deck_connection.dart';
import '../services/store.dart';
import '../services/tile_actions.dart';
import '../services/live_tiles.dart';
import '../theme.dart';
import '../widgets/custom_image.dart';
import '../widgets/deck_grid.dart';
import '../widgets/deck_tile_view.dart';
import '../widgets/icon_library.dart';
import '../widgets/live_tile.dart';
import '../widgets/wallpaper.dart';
import 'perf_screen.dart';
import 'tile_edit_screen.dart';

/// Mở một ô thư mục: lưới các ô con, giống một trang nhỏ. Có nút quay ra và
/// chế độ sửa riêng (kéo-thả, thêm, xoá ô con).
class FolderScreen extends StatefulWidget {
  final int pageIndex;
  final int slot;

  const FolderScreen({super.key, required this.pageIndex, required this.slot});

  @override
  State<FolderScreen> createState() => _FolderScreenState();
}

class _FolderScreenState extends State<FolderScreen> {
  bool _editing = false;

  String _key(int child) => '${widget.pageIndex}:${widget.slot}/$child';

  /// Thư mục có thể bị đổi chỗ/xoá ở nơi khác (bố cục từ máy tính gửi về):
  /// không còn là thư mục thì đóng màn hình này.
  DeckTile? _folder(Store store) {
    if (widget.pageIndex >= store.pages.length) return null;
    final tile = store.pages[widget.pageIndex].tiles[widget.slot];
    return tile.kind == TileKind.folder ? tile : null;
  }

  Future<void> _edit(int child, DeckTile tile) async {
    HapticFeedback.selectionClick();
    final store = context.read<Store>();
    final result = await Navigator.of(context).push<DeckTile>(
      MaterialPageRoute(
          builder: (_) => TileEditScreen(tile: tile, allowFolder: false)),
    );
    if (result == null || !mounted) return;
    await store.setChild(widget.pageIndex, widget.slot, child, result);
    if (!mounted) return;
    if (result.isEmpty && !tile.isEmpty) {
      showDeckSnack(context, t('Đã xoá ô'),
          actionLabel: t('Hoàn tác'),
          seconds: 5,
          onAction: () =>
              store.setChild(widget.pageIndex, widget.slot, child, tile));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    // Ô nào cần gì của kết nối thì tự theo dõi (LiveTile).
    final conn = context.read<DeckConnection>();
    final folder = _folder(store);
    if (folder == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return const Scaffold();
    }
    final children = List<DeckTile>.generate(DeckPage.maxSlots, folder.child);
    final firstEmpty = firstOpenSlot(children, store.capacity);
    final page = store.pages[widget.pageIndex];
    final look = store.look.copyWith(overWallpaper: page.wallpaper.isNotEmpty);
    final image = imageKeyOf(folder.front.icon);

    return Scaffold(
      backgroundColor: DeckColors.bg,
      body: Stack(fit: StackFit.expand, children: [
        DeckBackground(wallpaper: page.wallpaper, dim: page.wallDim),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 14, 10),
            child: Column(
              children: [
                SizedBox(
                  height: 46,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: t('Quay lại'),
                        icon: Icon(Icons.arrow_back_rounded,
                            color: DeckColors.text),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      if (image != null)
                        CustomImage(image, width: 24, height: 24)
                      else
                        Icon(
                            IconLibrary.lookup(folder.front.icon) ??
                                Icons.folder_rounded,
                            size: 20,
                            color: DeckColors.swatch(folder.front.accent)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          folder.front.label.isEmpty
                              ? t('Thư mục')
                              : folder.front.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: DeckColors.text,
                              fontSize: 15,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (_editing)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(t('Giữ và kéo để đổi chỗ'),
                              style: TextStyle(
                                  color: DeckColors.muted, fontSize: 11)),
                        ),
                      IconButton(
                        tooltip: _editing ? t('Xong') : t('Sửa thư mục'),
                        icon: Icon(
                            _editing ? Icons.check_rounded : Icons.edit_rounded,
                            color: _editing
                                ? DeckColors.accent
                                : DeckColors.muted),
                        onPressed: () => setState(() => _editing = !_editing),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: DeckGrid(
                    tiles: children,
                    rows: store.rows,
                    editing: _editing,
                    onSwap: (a, b) =>
                        store.swapChildren(widget.pageIndex, widget.slot, a, b),
                    buildTile: (i, tile) => LiveTile(
                      tile: tile,
                      liveKey: _key(i),
                      builder: (_, s) => DeckTileView(
                        tile: tile,
                        app: s.app,
                        status: s.status,
                        pending: s.pending,
                        look: look,
                        editing: _editing,
                        flipped: store.isFlippedKey(_key(i)),
                        isFirstEmpty: i == firstEmpty,
                        live: s.live,
                        onTap: () {
                          if (_editing || tile.isEmpty) {
                            _edit(i, tile);
                          } else if (tile.kind == TileKind.stat) {
                            Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => const PerfScreen()));
                          } else {
                            fireTile(context, tile, flipKey: _key(i));
                          }
                        },
                        onHold: tile.kind == TileKind.timer
                            ? () {
                                if (context.read<TileTimers>().reset(_key(i))) {
                                  HapticFeedback.mediumImpact();
                                } else {
                                  _edit(i, tile);
                                }
                              }
                            : null,
                        onEdit: () => _edit(i, tile),
                        onForceClose: () {
                          if (tile.appId != null) conn.close(tile.appId!);
                        },
                        onPickWindow: tile.appId == null
                            ? null
                            : (w) => conn.focusWindow(tile.appId!, w.hwnd),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}
