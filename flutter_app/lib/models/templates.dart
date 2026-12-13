import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'deck.dart';

/// Bố cục mẫu cho lần chạy đầu (và ⚙ → Bố cục mẫu): dựng sẵn một trang hợp
/// với việc người dùng hay làm, thay vì để họ nhìn một lưới trống.
///
/// Ô ứng dụng tìm theo tên exe trong danh sách app của máy tính. App nào máy
/// không có thì bỏ ô đó, các ô sau dồn lên — không để lại ô hỏng.
class DeckTemplate {
  final String id;
  final String name;
  final String hint;
  final IconData icon;
  final List<DeckPage> Function(AppFinder find) build;

  const DeckTemplate(this.id, this.name, this.hint, this.icon, this.build);

  static List<DeckTemplate> get all => [
        DeckTemplate('streamer', t('Streamer'),
            t('OBS: phát, ghi, mic, cảnh · Discord · nhạc'),
            Icons.videocam_rounded, _streamer),
        DeckTemplate('gamer', t('Game thủ'),
            t('FPS, nhiệt độ · Steam, Discord · mic, tai nghe'),
            Icons.sports_esports_rounded, _gamer),
        DeckTemplate('office', t('Văn phòng'),
            t('Trình duyệt, Office · Pomodoro · độ sáng, chế độ tối'),
            Icons.work_rounded, _office),
        DeckTemplate('video', t('Dựng video'),
            t('Premiere, DaVinci, CapCut · cắt, hoàn tác, xuất'),
            Icons.movie_rounded, _video),
      ];
}

/// Tìm app_id theo tên exe (không phân biệt hoa thường). null nếu máy tính
/// không có app nào khớp.
typedef AppFinder = String? Function(List<String> exes);

AppFinder appFinder(Iterable<RemoteApp> catalog) {
  final byExe = <String, String>{};
  for (final a in catalog) {
    byExe.putIfAbsent(a.exe.toLowerCase(), () => a.id);
  }
  return (exes) {
    for (final e in exes) {
      final id = byExe[e.toLowerCase()];
      if (id != null) return id;
    }
    return null;
  };
}

// ------------------------------------------------------------------ dựng ô

DeckTile _app(AppFinder find, List<String> exes, [String label = '']) {
  final id = find(exes);
  if (id == null) return DeckTile.empty;
  return DeckTile(kind: TileKind.app, appId: id, front: TileFace(label: label));
}

DeckTile _macro(String label, String keys, String icon, [int accent = 0]) =>
    DeckTile(
      kind: TileKind.macro,
      front: TileFace(label: label, keys: keys.split('\n'), icon: icon,
          accent: accent),
    );

DeckTile _sys(String action, String label, String icon, [int accent = 0]) =>
    DeckTile(
      kind: TileKind.system,
      params: {'action': action},
      front: TileFace(label: label, icon: icon, accent: accent),
    );

DeckTile _obs(String action, String label, String icon, [int accent = 0]) =>
    DeckTile(
      kind: TileKind.obs,
      params: {'action': action},
      front: TileFace(label: label, icon: icon, accent: accent),
    );

DeckTile _stat(String stat, String label, [int accent = 0]) => DeckTile(
      kind: TileKind.stat,
      params: {'stat': stat},
      front: TileFace(label: label, accent: accent),
    );

DeckTile _media(String action, [bool wide = false]) => DeckTile(
      kind: TileKind.media,
      span: wide ? 2 : 1,
      front: TileFace(mediaAction: action),
    );

DeckTile _folder(String label, List<DeckTile> children, String icon) {
  final kids = children.where((c) => !c.isEmpty).toList();
  if (kids.isEmpty) return DeckTile.empty;
  return DeckTile(
    kind: TileKind.folder,
    front: TileFace(label: label, icon: icon, accent: 1),
    children: kids,
  );
}

/// Bỏ ô trống (app máy không có), giữ thứ tự. Ô rộng mà rơi vào cột cuối
/// thì thành ô thường cho khỏi che nhầm.
DeckPage _page(String name, List<DeckTile> tiles) {
  final kept = tiles.where((x) => !x.isEmpty).toList();
  final out = <DeckTile>[];
  for (final tile in kept) {
    if (out.length >= DeckPage.maxSlots) break;
    if (tile.isWide) {
      if (out.length % 5 == 4) {
        out.add(tile.copyWith(span: 1));
        continue;
      }
      out
        ..add(tile)
        ..add(DeckTile.empty); // chỗ bị ô rộng che
      continue;
    }
    out.add(tile);
  }
  return DeckPage(name: name, tiles: out);
}

// --------------------------------------------------------------- các mẫu

const _browsers = ['chrome.exe', 'msedge.exe', 'firefox.exe', 'brave.exe',
    'opera.exe', 'coccoc.exe'];

List<DeckPage> _streamer(AppFinder f) => [
      _page(t('Stream'), [
        _obs('stream', t('Phát'), 'live', 5),
        _obs('record', t('Ghi hình'), 'record', 5),
        _sys('mic', t('Mic'), 'mic', 2),
        _app(f, ['obs64.exe', 'obs.exe'], 'OBS'),
        _app(f, ['discord.exe']),
        _media('playpause', true),
        _media('next'),
        _macro(t('Chụp màn hình'), 'win+shift+s', 'image'),
        _sys('audio_out', t('Loa / tai nghe'), 'headset', 1),
        _folder(t('Ứng dụng'), [
          _app(f, ['spotify.exe']),
          _app(f, ['streamlabs obs.exe', 'streamlabs desktop.exe']),
          _app(f, _browsers),
          _app(f, ['vlc.exe']),
        ], 'folder'),
      ]),
    ];

List<DeckPage> _gamer(AppFinder f) => [
      _page(t('Game'), [
        _stat('fps', 'FPS', 2),
        _stat('cpuTemp', t('CPU'), 4),
        _stat('gpuTemp', t('GPU'), 5),
        _sys('mic', t('Mic'), 'mic', 2),
        _sys('audio_out', t('Loa / tai nghe'), 'headset', 1),
        _app(f, ['steam.exe']),
        _app(f, ['discord.exe']),
        _app(f, ['epicgameslauncher.exe']),
        _macro(t('Ghi 30 giây cuối'), 'win+alt+g', 'record', 5),
        _media('playpause'),
        _folder(t('Thêm'), [
          _app(f, ['battle.net.exe']),
          _app(f, ['riotclientservices.exe', 'riotclient.exe']),
          _app(f, ['ubisoftconnect.exe']),
          _app(f, ['eadesktop.exe']),
          _macro('Xbox Game Bar', 'win+g', 'gamepad'),
          _macro(t('Chụp màn hình'), 'win+alt+prtsc', 'image'),
        ], 'folder'),
      ]),
    ];

List<DeckPage> _office(AppFinder f) => [
      _page(t('Văn phòng'), [
        _app(f, _browsers),
        _app(f, ['outlook.exe', 'olk.exe']),
        _app(f, ['winword.exe']),
        _app(f, ['excel.exe']),
        _app(f, ['ms-teams.exe', 'teams.exe', 'zoom.exe']),
        _sys('mic', t('Mic'), 'mic', 2),
        const DeckTile(
          kind: TileKind.timer,
          params: {'seconds': 1500, 'mode': 'pomodoro'},
          front: TileFace(label: 'Pomodoro', accent: 4),
        ),
        _macro(t('Khoá máy'), 'win+l', 'lock'),
        _sys('brightness_down', t('Tối hơn'), 'brightness'),
        _sys('brightness_up', t('Sáng hơn'), 'sun'),
        _sys('dark_mode', t('Sáng / tối'), 'moon', 6),
        _macro(t('Hiện desktop'), 'win+d', 'desktop'),
      ]),
    ];

List<DeckPage> _video(AppFinder f) => [
      _page(t('Dựng video'), [
        _app(f, ['adobe premiere pro.exe']),
        _app(f, ['resolve.exe']),
        _app(f, ['capcut.exe']),
        _app(f, ['afterfx.exe']),
        _app(f, ['photoshop.exe']),
        _macro(t('Phát / dừng'), 'space', 'play', 2),
        _macro(t('Cắt'), 'ctrl+k', 'cut', 5),
        _macro(t('Hoàn tác'), 'ctrl+z', 'undo'),
        _macro(t('Làm lại'), 'ctrl+shift+z', 'redo'),
        _macro(t('Lưu'), 'ctrl+s', 'save', 3),
        _macro(t('Đánh dấu'), 'm', 'flag', 4),
        _macro(t('Xuất'), 'ctrl+m', 'upload', 1),
      ]),
    ];
