import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/deck.dart';
import '../services/deck_connection.dart';
import '../services/live_tiles.dart';

/// Mọi thứ thay đổi theo máy tính mà một ô cần để vẽ.
class TileState {
  final RemoteApp? app;
  final AppStatus status;
  final bool pending;

  /// Trạng thái thật (số đo, đồng hồ, mic đang tắt...). null: ô thường.
  final LiveFace? live;

  const TileState(
      {this.app,
      this.status = const AppStatus(),
      this.pending = false,
      this.live});
}

/// Ô có trạng thái thật: chỉ dựng lại khi trạng thái của chính ô đó đổi
/// (app của nó mở/đóng, bài đang phát, mic, OBS, đồng hồ...), không kéo cả
/// lưới theo.
class LiveTile extends StatelessWidget {
  final DeckTile tile;

  /// Khoá của ô ("trang:ô" hoặc "trang:ô/ô con") — đồng hồ hẹn giờ gắn theo.
  final String liveKey;
  final Widget Function(BuildContext context, TileState state) builder;

  const LiveTile({
    super.key,
    required this.tile,
    required this.liveKey,
    required this.builder,
  });

  static bool isLive(DeckTile tile) => switch (tile.kind) {
        TileKind.media => tile.front.mediaAction == 'playpause',
        TileKind.system ||
        TileKind.obs ||
        TileKind.stat ||
        TileKind.timer ||
        TileKind.plugin =>
          true,
        _ => false,
      };

  @override
  Widget build(BuildContext context) {
    // select: máy tính báo gì cũng được, ô này không đổi thì không vẽ lại.
    final (app, status, pending) =
        context.select<DeckConnection, (RemoteApp?, AppStatus, bool)>((c) => (
              tile.appId == null ? null : c.catalogById[tile.appId],
              c.statusOf(tile.appId),
              c.isPending(tile.appId),
            ));
    if (!isLive(tile)) {
      return builder(
          context, TileState(app: app, status: status, pending: pending));
    }
    final conn = context.read<DeckConnection>();
    final timers = context.read<TileTimers>();
    final Listenable source = switch (tile.kind) {
      TileKind.media => conn.nowPlaying,
      TileKind.system => conn.system,
      TileKind.obs => conn.obs,
      TileKind.timer => timers,
      TileKind.plugin => conn.pluginStates,
      _ => conn.perfLive,
    };
    return ListenableBuilder(
      listenable: source,
      builder: (context, _) => builder(
          context,
          TileState(
            app: app,
            status: status,
            pending: pending,
            live: liveFaceOf(tile, key: liveKey, conn: conn, timers: timers),
          )),
    );
  }
}

/// Những luồng trạng thái mà các ô [tiles] cần agent gửi (để bật/tắt theo
/// dõi đúng lúc). Tính cả ô trong thư mục.
Set<String> watchesFor(Iterable<DeckTile> tiles) {
  final out = <String>{};
  void visit(DeckTile tile) {
    switch (tile.kind) {
      case TileKind.media:
        if (tile.front.mediaAction == 'playpause') out.add('now_playing_watch');
      case TileKind.system:
        out.add('system_watch');
      case TileKind.obs:
        out.add('obs_watch');
      case TileKind.stat:
        out.add('perf_watch');
      case TileKind.folder:
        tile.children.forEach(visit);
      default:
        break;
    }
  }

  tiles.forEach(visit);
  return out;
}

/// Các lệnh plugin có ô (để hỏi trạng thái định kỳ).
List<(String, String)> pluginItemsOf(Iterable<DeckTile> tiles) {
  final out = <(String, String)>{};
  void visit(DeckTile tile) {
    if (tile.kind == TileKind.plugin && tile.param('plugin').isNotEmpty) {
      out.add((tile.param('plugin'), tile.param('action')));
    }
    if (tile.kind == TileKind.folder) tile.children.forEach(visit);
  }

  tiles.forEach(visit);
  return out.toList();
}
