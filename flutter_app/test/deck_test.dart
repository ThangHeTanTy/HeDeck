// Kiểm tra phần bố cục: ô mới (thông số, ô rộng, thư mục), xếp lưới, kéo-thả,
// hoàn tác, bố cục mẫu, xuất/nhập, nhiều máy tính, hẹn giờ, ô sống.
//
//     flutter test

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hedeck/models/deck.dart';
import 'package:hedeck/models/perf.dart';
import 'package:hedeck/models/templates.dart';
import 'package:hedeck/services/deck_connection.dart';
import 'package:hedeck/services/device_identity.dart';
import 'package:hedeck/services/image_store.dart';
import 'package:hedeck/services/live_tiles.dart';
import 'package:hedeck/services/store.dart';
import 'package:hedeck/theme.dart';
import 'package:hedeck/widgets/app_icon.dart';
import 'package:hedeck/widgets/deck_grid.dart';
import 'package:hedeck/widgets/deck_tile_view.dart';
import 'package:hedeck/widgets/expand_route.dart';
import 'package:hedeck/widgets/live_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

DeckTile tile(String label, {TileKind kind = TileKind.macro, int span = 1}) =>
    DeckTile(
      kind: kind,
      span: span,
      front: TileFace(label: label, keys: const ['ctrl+c']),
    );

RemoteApp app(String id, String exe) => RemoteApp(id: id, name: id, exe: exe);

void main() {
  group('ô và bố cục', () {
    test('ô mới lưu rồi đọc lại giữ nguyên thông số, ô rộng, ô con', () {
      final folder = DeckTile(
        kind: TileKind.folder,
        front: const TileFace(label: 'Game'),
        children: [tile('a'), DeckTile.empty, tile('b')],
      );
      final url = const DeckTile(
          kind: TileKind.url, params: {'url': 'youtube.com'}, span: 2);
      final back = DeckTile.fromJson(
          jsonDecode(jsonEncode(folder.toJson())) as Map<String, dynamic>);
      expect(back.kind, TileKind.folder);
      expect(back.child(0).front.label, 'a');
      expect(back.child(2).front.label, 'b');
      expect(back.child(14).isEmpty, isTrue);
      final u = DeckTile.fromJson(
          jsonDecode(jsonEncode(url.toJson())) as Map<String, dynamic>);
      expect(u.param('url'), 'youtube.com');
      expect(u.isWide, isTrue);
    });

    test('bố cục bản cũ (không có trường mới) vẫn đọc được', () {
      final old = DeckTile.fromJson(
          {'kind': 'app', 'appId': 'x', 'label': 'Chrome', 'accent': 2});
      expect(old.params, isEmpty);
      expect(old.span, 1);
      expect(old.children, isEmpty);
      expect(old.front.label, 'Chrome');
      // Loại ô lạ (bản mới hơn) thành ô trống, không sập.
      expect(DeckTile.fromJson({'kind': 'loai_moi'}).isEmpty, isTrue);
    });

    test('thư mục không lồng thư mục', () {
      final t = DeckTile.fromJson({
        'kind': 'folder',
        'children': [
          {'kind': 'folder', 'children': []},
          {'kind': 'macro'},
        ],
      });
      expect(t.child(0).isEmpty, isTrue);
      expect(t.child(1).kind, TileKind.macro);
    });

    test('ô rộng chiếm thêm ô bên phải, không tràn sang hàng sau', () {
      final tiles = List<DeckTile>.filled(15, DeckTile.empty, growable: true);
      tiles[1] = tile('rộng', span: 2);
      tiles[4] = tile('cuối hàng', span: 2); // cột cuối: thành ô thường
      tiles[7] = tile('giữa', span: 2);
      final cells = deckCells(tiles, 10, 5);
      final slots = cells.map((c) => c.slot).toList();
      expect(slots, isNot(contains(2))); // bị ô 1 che
      expect(slots, isNot(contains(8))); // bị ô 7 che
      expect(slots, contains(5));
      expect(cells.firstWhere((c) => c.slot == 1).span, 2);
      expect(cells.firstWhere((c) => c.slot == 4).span, 1);
      expect(cells.firstWhere((c) => c.slot == 7).col, 2);
      // Dọc (2 cột): ô 1 ở cột cuối nên không rộng.
      final portrait = deckCells(tiles, 10, 2);
      expect(portrait.firstWhere((c) => c.slot == 1).span, 1);
    });

    test('ô trống thì không rộng dù có span', () {
      final tiles = [const DeckTile(span: 2), tile('x')];
      expect(deckCells(tiles, 2, 5).length, 2);
    });

    test('chỗ trống đầu tiên bỏ qua chỗ bị ô rộng che', () {
      final tiles = List<DeckTile>.filled(15, DeckTile.empty, growable: true);
      tiles[0] = tile('rộng', span: 2);
      expect(firstOpenSlot(tiles, 10), 2);
      expect(DeckPage(name: 'x', tiles: tiles).firstEmptySlot(10), 2);
      tiles[0] = tile('thường');
      expect(firstOpenSlot(tiles, 10), 1);
    });

    test('xuất rồi nhập bố cục giữ nguyên trang và số hàng', () {
      final pages = [
        DeckPage(name: 'Một', tiles: [tile('a')]),
        DeckPage(name: 'Hai', tiles: [DeckTile.empty, tile('b', span: 2)]),
      ];
      final text = jsonEncode(layoutExport(pages, 3));
      final parsed = layoutImport(jsonDecode(text));
      expect(parsed, isNotNull);
      final (back, rows) = parsed!;
      expect(rows, 3);
      expect(back.map((p) => p.name), ['Một', 'Hai']);
      expect(back[1].tiles[1].isWide, isTrue);
      expect(layoutImport({'pages': []}), isNull);
      expect(layoutImport('chữ thường'), isNull);
      expect(layoutImport({'pages': 'x'}), isNull);
    });
  });

  group('bố cục mẫu', () {
    test('lấy đúng app theo exe, app máy không có thì bỏ, không để ô hỏng', () {
      final find = appFinder([
        app('obs', 'obs64.exe'),
        app('dc', 'Discord.exe'),
        app('steam', 'steam.exe'),
        app('chrome', 'chrome.exe'),
      ]);
      for (final tpl in DeckTemplate.all) {
        final pages = tpl.build(find);
        expect(pages, isNotEmpty, reason: tpl.id);
        for (final p in pages) {
          for (var i = 0; i < p.tiles.length; i++) {
            final x = p.tiles[i];
            if (x.kind == TileKind.app) {
              expect(x.appId, isNotNull, reason: '${tpl.id} ô $i');
            }
            // Ô rộng không nằm ở cột cuối, và ô nó che phải trống.
            if (x.isWide) {
              expect(i % 5, lessThan(4), reason: '${tpl.id} ô $i');
              expect(p.tiles[i + 1].isEmpty, isTrue, reason: '${tpl.id} ô $i');
            }
          }
        }
      }
      final stream = DeckTemplate.all.first.build(find).first;
      expect(stream.tiles.where((x) => x.appId == 'obs'), hasLength(1));
      expect(stream.tiles.where((x) => x.appId == 'dc'), hasLength(1));
    });

    test('máy không có app nào vẫn dựng được (ô hệ thống, macro)', () {
      final find = appFinder(const []);
      for (final tpl in DeckTemplate.all) {
        final tiles = tpl.build(find).expand((p) => p.tiles);
        expect(tiles.where((x) => !x.isEmpty), isNotEmpty, reason: tpl.id);
        expect(tiles.where((x) => x.kind == TileKind.app), isEmpty);
      }
    });
  });

  group('Store', () {
    late Store store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = Store();
      await store.load();
    });

    test('kéo-thả đổi chỗ hai ô, trạng thái lật đi theo ô', () async {
      await store.setTile(0, 0, tile('a'));
      await store.setTile(0, 3, tile('b'));
      await store.toggleFlip(0, 0);
      await store.swapTiles(0, 0, 3);
      expect(store.pages[0].tiles[3].front.label, 'a');
      expect(store.pages[0].tiles[0].front.label, 'b');
      expect(store.isFlipped(0, 3), isTrue);
      expect(store.isFlipped(0, 0), isFalse);
    });

    test('kéo sang trang khác vào chỗ trống đầu tiên; trang đầy thì thôi',
        () async {
      await store.setTile(0, 2, tile('a'));
      await store.setTile(1, 0, tile('x'));
      expect(await store.moveToPage(0, 2, 1), isTrue);
      expect(store.pages[1].tiles[1].front.label, 'a');
      expect(store.pages[0].tiles[2].isEmpty, isTrue);
      for (var i = 0; i < store.capacity; i++) {
        await store.setTile(1, i, tile('đầy $i'));
      }
      await store.setTile(0, 0, tile('b'));
      expect(await store.moveToPage(0, 0, 1), isFalse);
      expect(store.pages[0].tiles[0].front.label, 'b');
    });

    test('sửa và đổi chỗ ô con trong thư mục', () async {
      await store.setTile(
          0, 1, const DeckTile(kind: TileKind.folder));
      await store.setChild(0, 1, 0, tile('con 1'));
      await store.setChild(0, 1, 4, tile('con 2'));
      await store.swapChildren(0, 1, 0, 4);
      final f = store.pages[0].tiles[1];
      expect(f.child(4).front.label, 'con 1');
      expect(f.child(0).front.label, 'con 2');
    });

    test('hoàn tác xoá trang: trang về đúng chỗ cũ', () async {
      await store.renamePage(1, 'Giải trí');
      await store.addPage();
      final removed = store.pages[1];
      await store.removePage(1);
      expect(store.pages.map((p) => p.name), isNot(contains('Giải trí')));
      await store.insertPage(1, removed);
      expect(store.pages[1].name, 'Giải trí');
    });

    test('chủ đề, màu nhấn, hình nền: sao lưu rồi khôi phục giữ nguyên',
        () async {
      final key = 'a' * 32;
      await store.setTheme(id: 'oled', accent: 3);
      await store.setWallpaper(1, 'img:$key', 55);
      await store.setLook(const TileLook(flat: true, names: false));
      final saved =
          jsonDecode(jsonEncode(store.backupData())) as Map<String, dynamic>;

      SharedPreferences.setMockInitialValues({});
      final other = Store();
      await other.load();
      expect(other.themeId, 'dark');
      expect(other.look.names, isTrue);
      expect(await other.restoreBackup(saved), isTrue);
      expect(other.themeId, 'oled');
      expect(other.accent, 3);
      expect(other.look.flat, isTrue);
      expect(other.look.names, isFalse);
      expect(other.pages[1].wallpaper, 'img:$key');
      expect(other.pages[1].wallDim, 55);
      expect(other.pages[0].wallpaper, isEmpty);
      expect(other.allImageKeys, {key});
    });

    test('bật tắt sáng/tối nhớ chủ đề đã chọn cho mỗi bên', () async {
      await store.setTheme(id: 'plum');
      await store.setDark(false);
      expect(store.dark, isFalse);
      await store.setTheme(id: 'cream');
      await store.setDark(true);
      expect(store.themeId, 'plum');
      await store.setDark(false);
      expect(store.themeId, 'cream');
      await store.setDark(true);
      await store.setTheme(id: 'dark');
    });

    test('hình nền cho mọi trang cùng lúc', () async {
      await store.setWallpaper(null, 'g:ocean', 20);
      expect(store.pages.map((p) => p.wallpaper).toSet(), {'g:ocean'});
    });

    test('bố cục sửa trên máy tính: chỉ nhận bản mới hơn', () async {
      final data = {
        'pages': [
          DeckPage(name: 'Từ PC', tiles: [tile('pc')]).toJson()
        ],
        'rows': 3,
        'theme': 'light',
        'accent': 5,
      };
      await store.setTheme(id: 'oled', accent: 2);
      expect(await store.applyPcLayout(data, 2), isTrue);
      expect(store.themeId, 'oled'); // sửa ô trên máy tính không đổi chủ đề
      expect(store.accent, 2);
      expect(store.pages.single.name, 'Từ PC');
      expect(store.rows, 3);
      expect(store.pcRev, 2);
      await store.renamePage(0, 'Sửa trên điện thoại');
      expect(await store.applyPcLayout(data, 2), isFalse);
      expect(store.pages.single.name, 'Sửa trên điện thoại');
    });

    test('nhiều máy tính: mỗi máy giữ bố cục và ghép cặp riêng', () async {
      await store.savePairing(
          host: '10.0.0.2',
          port: 8787,
          deviceId: 'dev-a',
          hostName: 'PC-A',
          fingerprint: 'fa');
      await store.renamePage(0, 'Của A');
      await store.setRows(3);
      final idA = store.profileId;

      await store.addPc();
      expect(store.isPaired, isFalse);
      expect(store.otherPcs.single.name, 'PC-A');
      expect(store.pages.first.name, isNot('Của A'));
      expect(store.profileId, isNot(idA));
      await store.savePairing(
          host: '10.0.0.3',
          port: 8787,
          deviceId: 'dev-b',
          hostName: 'PC-B',
          fingerprint: 'fb');
      await store.renamePage(0, 'Của B');

      await store.switchPc(idA);
      expect(store.hostName, 'PC-A');
      expect(store.deviceId, 'dev-a');
      expect(store.pages.first.name, 'Của A');
      expect(store.rows, 3);
      expect(store.otherPcs.single.name, 'PC-B');
      expect(store.otherPcs.single.pageCount, 2);

      final idB = store.otherPcs.single.id;
      await store.switchPc(idB);
      expect(store.hostName, 'PC-B');
      expect(store.pages.first.name, 'Của B');
      expect(store.rows, 2);

      // Đọc lại từ bộ nhớ (mở lại app) vẫn đúng.
      final again = Store();
      await again.load();
      expect(again.hostName, 'PC-B');
      expect(again.otherPcs.single.name, 'PC-A');
    });

    test('bỏ ghép thêm khi chưa ghép xong: quay lại máy cũ', () async {
      await store.savePairing(
          host: '10.0.0.2',
          port: 8787,
          deviceId: 'dev-a',
          hostName: 'PC-A',
          fingerprint: 'fa');
      await store.addPc();
      await store.switchPc(store.otherPcs.single.id);
      expect(store.hostName, 'PC-A');
      expect(store.isPaired, isTrue);
      // Máy "chưa ghép xong" không bị cất thành một máy rỗng.
      expect(store.otherPcs, isEmpty);
    });
  });

  group('hẹn giờ', () {
    const timer = DeckTile(
        kind: TileKind.timer, params: {'seconds': 90, 'mode': 'countdown'});

    test('chạm chạy, chạm lần nữa dừng, giữ để đặt lại', () {
      final timers = TileTimers();
      timers.tap('0:1', timer);
      expect(timers.of('0:1')!.running, isTrue);
      timers.tap('0:1', timer);
      final run = timers.of('0:1')!;
      expect(run.running, isFalse);
      expect(run.remaining, inInclusiveRange(88, 90));
      expect(timers.reset('0:1'), isTrue);
      expect(timers.of('0:1'), isNull);
      expect(timers.reset('0:1'), isFalse);
      timers.dispose();
    });

    test('mặt ô hẹn giờ hiện đồng hồ', () {
      final conn = DeckConnection(DeviceIdentity());
      final timers = TileTimers();
      final face =
          liveFaceOf(timer, key: '0:0', conn: conn, timers: timers);
      expect(face!.big, '01:30');
      expect(clock(3725), '1:02:05');
      timers.dispose();
    });
  });

  group('ô sống', () {
    test('ô số liệu đọc nhiệt độ, tô màu theo mức nóng', () {
      final conn = DeckConnection(DeviceIdentity());
      final timers = TileTimers();
      const stat = DeckTile(kind: TileKind.stat, params: {'stat': 'cpuTemp'});
      expect(liveFaceOf(stat, key: 'k', conn: conn, timers: timers)!.dim,
          isTrue);
      conn.perf = PerfSample.fromJson({
        'cpu': {'temp': 88.4, 'load': 40},
        'fps': {'fps': 143.6},
      });
      final face = liveFaceOf(stat, key: 'k', conn: conn, timers: timers)!;
      expect(face.big, '88°');
      expect(statValue('fps', conn.perf), '144');
      expect(statValue('gpuTemp', conn.perf), '—');
    });

    test('vòng tiến độ: đầy theo số đo, đổi màu khi nóng', () {
      PerfSample at(num temp, num load) => PerfSample.fromJson({
            'cpu': {'temp': temp, 'load': load},
          });
      final cool = at(50, 20), hot = at(96, 95);
      final a = statGauge('cpuTemp', cool)!, b = statGauge('cpuTemp', hot)!;
      expect(a, inInclusiveRange(0, 1));
      expect(b, inInclusiveRange(0, 1));
      expect(b, greaterThan(a));
      expect(statColor('cpuTemp', hot), isNot(statColor('cpuTemp', cool)));
      expect(statColor('cpuLoad', hot), isNot(statColor('cpuLoad', cool)));
      expect(statGauge('gpuTemp', cool), isNull);
    });

    test('ô plugin: hiện chữ và sáng khi bật, không hiện nguyên gói tin', () {
      expect(PluginState.parse({'label': '21°C', 'active': true}),
          const PluginState('21°C', true));
      expect(PluginState.parse('on'), const PluginState('', true));
      expect(PluginState.parse('tắt'), const PluginState('', false));
      expect(PluginState.parse('Phòng khách'),
          const PluginState('Phòng khách', false));
      expect(PluginState.parse(null), isNull);

      final conn = DeckConnection(DeviceIdentity());
      final timers = TileTimers();
      const plugin = DeckTile(
          kind: TileKind.plugin,
          params: {'plugin': 'phong', 'action': 'nhiet'});
      conn.pluginStates.value = {
        'phong|nhiet': PluginState.parse({'label': '21°C', 'active': true})!
      };
      final f = liveFaceOf(plugin, key: 'k', conn: conn, timers: timers)!;
      expect(f.caption, '21°C');
      expect(f.active, isTrue);
      timers.dispose();
    });

    test('trạng thái app giống hệt thì coi là bằng nhau (khỏi vẽ lại)', () {
      AppStatus read({bool active = false}) =>
          AppStatus(running: true, windows: 2, wins: [
            RemoteWindow.fromJson({'h': 1, 't': 'A', 'a': active}),
            RemoteWindow.fromJson(const {'h': 2, 't': 'B', 'a': false}),
          ]);
      expect(read(), read());
      expect(read().hashCode, read().hashCode);
      expect(read(active: true), isNot(read()));
    });

    test('ô mic theo trạng thái thật, ô OBS báo LIVE và thời gian', () {
      final conn = DeckConnection(DeviceIdentity());
      final timers = TileTimers();
      const mic = DeckTile(kind: TileKind.system, params: {'action': 'mic'});
      expect(liveFaceOf(mic, key: 'k', conn: conn, timers: timers), isNull);
      conn.system.value = SystemState.fromJson({
        'mic_muted': true,
        'dark': false,
        'outputs': [
          {'id': 'a', 'name': 'Loa', 'default': false},
          {'id': 'b', 'name': 'Tai nghe', 'default': true},
        ],
      });
      expect(liveFaceOf(mic, key: 'k', conn: conn, timers: timers)!.active,
          isTrue);
      expect(conn.system.value!.currentOutput, 'Tai nghe');

      const live = DeckTile(kind: TileKind.obs, params: {'action': 'stream'});
      conn.obs.value = ObsState.fromJson({'connected': false});
      expect(liveFaceOf(live, key: 'k', conn: conn, timers: timers)!.dim,
          isTrue);
      conn.obs.value = ObsState.fromJson(
          {'connected': true, 'streaming': true, 'stream_time': 754});
      final f = liveFaceOf(live, key: 'k', conn: conn, timers: timers)!;
      expect(f.active, isTrue);
      expect(f.caption, 'LIVE 12:34');
    });

    test('chỉ xin trạng thái mà các ô cần, kể cả ô trong thư mục', () {
      final tiles = [
        const DeckTile(kind: TileKind.media, front: TileFace(mediaAction: 'next')),
        const DeckTile(kind: TileKind.folder, children: [
          DeckTile(kind: TileKind.obs),
          DeckTile(kind: TileKind.plugin,
              params: {'plugin': 'ha', 'action': 'den'}),
        ]),
      ];
      expect(watchesFor(tiles), {'obs_watch'});
      expect(pluginItemsOf(tiles), [('ha', 'den')]);
      expect(
          watchesFor([
            const DeckTile(
                kind: TileKind.media, front: TileFace(mediaAction: 'playpause')),
            const DeckTile(kind: TileKind.stat),
          ]),
          {'now_playing_watch', 'perf_watch'});
    });

    test('nhiều nơi cùng cần một luồng: còn nơi cần thì chưa tắt', () {
      final conn = DeckConnection(DeviceIdentity());
      expect(conn.watch('perf_watch', 'deck', true), isTrue);
      expect(conn.watch('perf_watch', 'standby', true), isTrue);
      expect(conn.watch('perf_watch', 'standby', false), isTrue);
      expect(conn.watch('perf_watch', 'deck', false), isFalse);
    });

    test('ảnh bìa không đổi thì dùng lại, khỏi giải mã lại', () {
      final art = base64Encode([1, 2, 3, 4]);
      final a = NowPlaying.fromJson({'title': 'x', 'art': art});
      final b = NowPlaying.fromJson({'title': 'y', 'art': art}, a, art);
      expect(identical(a.art, b.art), isTrue);
      expect(NowPlaying.fromJson({'title': 'z'}).art, isNull);
    });
  });

  group('icon và ảnh', () {
    Uint8List fill(List<List<int>> colors) => Uint8List.fromList([
          for (var i = 0; i < 1200; i++) ...colors[i % colors.length],
        ]);

    test('màu chủ đạo: lấy màu tươi, bỏ qua trắng đen và chỗ trong suốt', () {
      final c = dominantColor(fill([
        [255, 255, 255, 255],
        [20, 60, 230, 255],
        [0, 0, 0, 255],
        [250, 20, 20, 0],
      ]))!;
      expect(c.b, greaterThan(c.r));
      expect(c.b, greaterThan(c.g));
      expect(
          dominantColor(fill([
            [240, 240, 240, 255],
            [15, 15, 15, 255],
          ])),
          isNull);
    });

    test('agent bản cũ gửi thẳng icon: app tự tính mã, cùng ảnh cùng mã', () {
      expect(iconKeyOf(null), '');
      expect(iconKeyOf('iVBORw0KGgo='), iconKeyOf('iVBORw0KGgo='));
      expect(iconKeyOf('iVBORw0KGgo='), isNot(iconKeyOf('iVBORw0KGgp=')));
    });

    test('mã ảnh tự chọn khớp cách tính của agent', () {
      final key = ImageStore.keyOf(Uint8List.fromList(utf8.encode('hedeck')));
      expect(ImageStore.isKey(key), isTrue);
      // hashlib.sha256(b"hedeck").hexdigest()[:32]
      expect(key, '7a27778885fe076be8249956cc814872');
      expect(ImageStore.isKey('../../etc/passwd'), isFalse);
      expect(imageKeyOf('img:$key'), key);
      expect(imageKeyOf('image'), isNull);
    });
  });

  testWidgets('ô app nhiều cửa sổ: chạm số chọn cửa sổ, chạm icon mở app',
      (tester) async {
    for (final size in const [Size(150, 126), Size(150, 80), Size(76, 90)]) {
      final picked = <int>[];
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox.fromSize(
              size: size,
              child: DeckTileView(
                key: ValueKey(size),
                tile: const DeckTile(kind: TileKind.app, appId: 'a'),
                app: app('a', 'a.exe'),
                look: const TileLook(),
                status: const AppStatus(running: true, windows: 2, wins: [
                  RemoteWindow(11, 'Một', active: true),
                  RemoteWindow(22, 'Hai'),
                ]),
                onTap: () => taps++,
                onEdit: () {},
                onForceClose: () {},
                onPickWindow: (w) => picked.add(w.hwnd),
              ),
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('1'), findsOneWidget, reason: '$size');
      expect(find.text('2'), findsOneWidget, reason: '$size');
      await tester.tap(find.text('2'));
      await tester.tap(find.text('1'));
      expect(picked, [22, 11], reason: '$size');
      expect(taps, 0);
      final box = tester.getRect(find.byType(DeckTileView));
      await tester.tapAt(box.bottomCenter - const Offset(0, 14));
      await tester.pump(const Duration(milliseconds: 400));
      expect(taps, 1, reason: '$size');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('thư mục bung ra từ đúng ô của nó, đóng thì thu về ô đó',
      (tester) async {
    const pageKey = ValueKey('trang');
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.bottomRight,
        child: Builder(
          builder: (context) => GestureDetector(
            onTap: () => Navigator.of(context).push(expandRoute<void>(
                context, const ColoredBox(key: pageKey, color: Colors.teal))),
            child: Container(
                key: const ValueKey('o'),
                width: 120,
                height: 80,
                color: Colors.red),
          ),
        ),
      ),
    ));
    final from = tester.getRect(find.byKey(const ValueKey('o')));
    final full = Offset.zero & tester.getSize(find.byType(MaterialApp));
    Rect shown() => tester.getRect(find.byKey(pageKey));

    await tester.tap(find.byKey(const ValueKey('o')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect((shown().center - from.center).distance, lessThan(20));
    await tester.pump(const Duration(milliseconds: 80));
    final mid = shown();
    expect(mid.width, inExclusiveRange(from.width, full.width));
    await tester.pumpAndSettle();
    expect(shown(), full);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 225));
    expect((shown().center - from.center).distance, lessThan(20));
    await tester.pumpAndSettle();
    expect(find.byKey(pageKey), findsNothing);
  });

  testWidgets('lưới: ô rộng và kéo-thả đổi chỗ khi đang sửa', (tester) async {
    var tiles = List<DeckTile>.generate(
        15, (i) => i < 3 ? tile('ô $i', span: i == 1 ? 2 : 1) : DeckTile.empty);
    final swaps = <(int, int)>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 320,
          child: StatefulBuilder(
            builder: (context, setState) => DeckGrid(
              tiles: tiles,
              rows: 2,
              editing: true,
              onSwap: (a, b) => setState(() {
                swaps.add((a, b));
                tiles = List.of(tiles);
                final x = tiles[a];
                tiles[a] = tiles[b];
                tiles[b] = x;
              }),
              buildTile: (slot, t) => Container(
                key: ValueKey('t$slot'),
                color: Colors.blueGrey,
                child: Text(t.front.label),
              ),
            ),
          ),
        ),
      ),
    ));
    // 10 chỗ, ô 1 rộng che ô 2 → 9 ô hiện.
    expect(find.byType(Positioned), findsNWidgets(9));
    final wide = tester.getSize(find.byKey(const ValueKey('t1')));
    final normal = tester.getSize(find.byKey(const ValueKey('t0')));
    expect(wide.width, greaterThan(normal.width * 1.9));

    // Giữ ô 0 rồi kéo sang ô 6.
    final from = tester.getCenter(find.byKey(const ValueKey('t0')));
    final to = tester.getCenter(find.byKey(const ValueKey('t6')));
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 700));
    await g.moveTo(to);
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(swaps, [(0, 6)]);
    expect(find.text('ô 0'), findsOneWidget);
  });
}
