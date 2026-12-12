import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../theme.dart';
import 'deck_connection.dart';
import 'live_tiles.dart';
import 'store.dart';

/// Snackbar chung của deck (nền ô, nổi, 2 giây).
void showDeckSnack(BuildContext context, String msg,
    {String? actionLabel, VoidCallback? onAction, int seconds = 2}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: DeckColors.tile,
    behavior: SnackBarBehavior.floating,
    duration: Duration(seconds: seconds),
    action: actionLabel == null
        ? null
        : SnackBarAction(
            label: actionLabel,
            textColor: DeckColors.accent,
            onPressed: onAction ?? () {}),
  ));
}

/// Chạy một ô. Dùng chung cho trang chính và trong thư mục.
///
/// [flipKey]: khoá lưu trạng thái lật của ô hai trạng thái ("trang:ô" hoặc
/// "trang:ô/ô con"). [openFolder]: mở thư mục (chỉ ô ở trang chính).
Future<void> fireTile(
  BuildContext context,
  DeckTile tile, {
  required String flipKey,
  VoidCallback? openFolder,
}) async {
  final conn = context.read<DeckConnection>();
  final store = context.read<Store>();

  // Hai loại chạy ngay trên điện thoại, không cần máy tính.
  if (tile.kind == TileKind.folder) {
    HapticFeedback.selectionClick();
    openFolder?.call();
    return;
  }
  if (tile.kind == TileKind.timer) {
    HapticFeedback.mediumImpact();
    context.read<TileTimers>().tap(flipKey, tile);
    return;
  }

  if (!conn.isOnline) {
    showDeckSnack(context, t('Chưa kết nối tới thiết bị'));
    return;
  }
  if (tile.kind.needsAgent12 && !conn.hasNewTiles) {
    showDeckSnack(context,
        t('Ô này cần HeDeck trên máy tính bản mới — mở HeDeck trên máy tính, bấm Cập nhật'),
        seconds: 4);
    return;
  }
  HapticFeedback.mediumImpact();

  // Ô hai trạng thái: mặt đang hiện quyết định hành động, bấm xong thì lật.
  final flipped = store.isFlippedKey(flipKey);
  final face = tile.face(flipped);

  switch (tile.kind) {
    case TileKind.app:
      if (tile.appId != null) conn.launch(tile.appId!);
      break;
    case TileKind.macro:
      if (face.keys.isNotEmpty) conn.macro(face.keys);
      break;
    case TileKind.media:
      if (face.mediaAction != null) conn.media(face.mediaAction!);
      break;
    case TileKind.appVolume:
      if (tile.appId != null && tile.volumeAction != null) {
        conn.appVolume(tile.appId!, tile.volumeAction!);
      }
      break;
    case TileKind.scene:
      if (tile.steps.isEmpty) return;
      conn.scene(tile.steps);
      final label = tile.front.label;
      showDeckSnack(
          context,
          label.isEmpty
              ? t('Đang chạy chế độ…')
              : t('Đang chạy "{0}"…', [label]));
      break;
    case TileKind.url:
      final url = tile.param('url');
      if (url.isEmpty) return;
      conn.openUrl(url);
      break;
    case TileKind.text:
      final text = tile.param('text');
      if (text.isEmpty) return;
      conn.typeSnippet(text, enter: tile.params['enter'] == true);
      break;
    case TileKind.system:
      final action = tile.param('action', 'mic');
      final devices = tile.params['devices'];
      conn.systemAction(action, {
        if (devices is List && devices.isNotEmpty) 'devices': devices,
      });
      break;
    case TileKind.obs:
      final action = tile.param('action', 'stream');
      final o = conn.obs.value;
      if (o != null && !o.connected) {
        showDeckSnack(
            context,
            o.error.isEmpty
                ? t('Chưa kết nối OBS — mở OBS, bật Tools → WebSocket Server Settings')
                : t(o.error),
            seconds: 4);
        return;
      }
      conn.obsAction(action, {
        for (final k in ['scene', 'source', 'input'])
          if (tile.param(k).isNotEmpty) k: tile.param(k),
      });
      break;
    case TileKind.plugin:
      conn.pluginRun(tile.param('plugin'), tile.param('action'));
      break;
    case TileKind.stat:
      // Ô số liệu chỉ để xem: chạm thì mở màn hình hiệu năng ở nơi gọi.
      return;
    case TileKind.folder:
    case TileKind.timer:
    case TileKind.empty:
      return;
  }

  if (tile.isToggle) await store.toggleFlipKey(flipKey);
}
