import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import 'deck_connection.dart' show SessionInfo;
import '../theme.dart';

/// Cấu hình lưu trên máy: thông tin ghép cặp và bố cục các trang.
class Store extends ChangeNotifier {
  static const _kHost = 'deck.host';
  static const _kPort = 'deck.port';
  static const _kFingerprint = 'deck.fingerprint';
  static const _kDeviceId = 'deck.deviceId';
  static const _kHostName = 'deck.hostName';
  static const _kPages = 'deck.pages';
  static const _kPagesBackup = 'deck.pages.backup';
  static const _kRows = 'deck.rows';
  static const _kFlipped = 'deck.flipped';
  static const _kWolMacs = 'deck.wolMacs';
  static const _kAutoSwitch = 'deck.autoSwitch';
  static const _kTopCollapsed = 'ui.topCollapsed';
  static const _kMediaCollapsed = 'ui.mediaCollapsed';
  static const _kSecondSource = 'ui.secondSource';
  static const _kStandby = 'ui.standby';
  static const _kLang = 'deck.lang';
  static const _kDark = 'deck.dark';
  static const _kTheme = 'deck.theme';
  static const _kLastDark = 'deck.theme.dark';
  static const _kLastLight = 'deck.theme.light';
  static const _kAccent = 'deck.accent';
  static const _kFlatTiles = 'deck.flatTiles';
  static const _kShowNames = 'deck.showNames';
  static const _kHighRefresh = 'ui.highRefresh';
  static const _kMouseSpeed = 'deck.mouseSpeed';
  static const _kWolBroadcast = 'deck.wolBroadcast';
  static const _kRemoteHost = 'deck.remoteHost';
  static const _kRelay = 'deck.relay';
  static const _kWakeKey = 'deck.wakeKey';
  static const _kRelayOn = 'deck.relayOn';
  static const _kScreenLevel = 'deck.screenLevel';
  static const _kPcRev = 'deck.pcRev';
  static const _kTemplateAsked = 'ui.templateAsked';
  static const _kProfiles = 'deck.profiles';
  static const _kProfileId = 'deck.profileId';

  /// Những khoá thuộc về một máy tính. Đổi máy là cất bộ khoá này của máy
  /// đang dùng đi và lấy bộ của máy kia ra (xem [switchPc]).
  static const pcKeys = [
    _kHost, _kPort, _kFingerprint, _kDeviceId, _kHostName, _kPages, _kRows,
    _kFlipped, _kWolMacs, _kWolBroadcast, _kRemoteHost, _kRelay, _kWakeKey,
    _kPcRev, _kSecondSource, _kProfileId,
  ];

  late SharedPreferences _prefs;

  String host = '';
  int port = 8787;
  String deviceId = '';
  String fingerprint = '';
  String hostName = '';
  List<DeckPage> pages = DeckPage.starter();

  /// MAC card mạng có dây của thiết bị, để bật máy bằng Wake-on-LAN. Phải lưu
  /// lại vì lúc cần bật máy thì agent đã tắt theo, không ai trả lời nữa.
  List<String> wolMacs = [];
  String wolBroadcast = '';

  bool get canWake => wolMacs.isNotEmpty;

  /// Địa chỉ Tailscale của máy tính (100.x.y.z): dùng khi ra khỏi mạng nhà.
  /// Rỗng nếu máy tính chưa cài Tailscale.
  String remoteHost = '';

  /// Trạm bật máy: điện thoại deck để ở nhà, nhận lệnh qua Tailscale rồi phát
  /// tín hiệu bật máy trong mạng nhà. Rỗng nếu chưa có trạm.
  String relayHost = '';
  int relayPort = 8788;
  String relayDevice = '';

  /// Khoá agent cấp để ký lệnh bật máy gửi tới trạm.
  String wakeKey = '';

  bool get canWakeRemotely =>
      relayHost.isNotEmpty && wakeKey.isNotEmpty && relayDevice != deviceId;

  /// Điện thoại này làm trạm bật máy (luôn để ở nhà, cắm sạc).
  bool relayEnabled = false;

  /// Chất lượng hình màn hình máy tính trong touchpad: low, mid, high.
  /// Rỗng: tự chọn (mid trong mạng nhà, low khi ở xa).
  String screenLevel = '';

  /// Ngôn ngữ giao diện.
  AppLang lang = AppLang.vi;

  /// Chủ đề đang dùng (xem DeckPalette.all) và màu nhấn: -1 là màu nhấn riêng
  /// của chủ đề, còn lại là số thứ tự trong DeckPalette.accents.
  String themeId = DeckPalette.dark.id;
  int accent = -1;

  /// Chủ đề tối hay sáng đã chọn gần nhất, cho nút trượt mặt trăng/mặt trời.
  String _lastDark = DeckPalette.dark.id;
  String _lastLight = DeckPalette.light.id;

  /// Đang ở chủ đề tối. Suy ra từ [themeId]; vẫn lưu và sao lưu riêng để app
  /// bản cũ đọc được.
  bool get dark => DeckPalette.byId(themeId).isDark;

  /// Đổi một trong các thứ này là phải dựng lại giao diện.
  String get themeKey => '$themeId/$accent';

  TileLook look = const TileLook();

  /// Màn hình 90/120 Hz thì chạy hết tốc độ.
  bool highRefresh = true;

  /// Trang đang xem. Đổi chủ đề, ngôn ngữ dựng lại cả màn hình; nhớ ở đây để
  /// vẫn đứng ở trang cũ. Không lưu lại.
  int currentPage = 0;

  /// Tự đổi trang theo app đang dùng trên thiết bị.
  bool autoSwitch = true;

  /// Thu gọn các nút trên thanh trên vào nút ☰.
  bool topCollapsed = false;

  /// Thu gọn thanh nhạc/âm lượng thành một nút ở góc phải dưới.
  bool mediaCollapsed = false;

  /// Nguồn màn hình phụ chọn lần trước: `m:` + số màn hình, hoặc `w:` +
  /// tên exe (hwnd đổi mỗi lần mở app nên nhớ theo chương trình).
  String secondSource = '';

  /// Màn hình chờ (đồng hồ khi đặt ngang). Lưu chung một chuỗi JSON.
  StandbySettings standby = const StandbySettings();

  /// Tốc độ con trỏ của touchpad, 0.5..3.
  double mouseSpeed = 1.4;

  /// Lần sửa bố cục trên máy tính (trang /bo-cuc của agent) đã nhận về.
  int pcRev = 0;

  /// Đã hỏi chọn bố cục mẫu lần đầu chưa.
  bool templateAsked = false;

  /// Các máy tính khác đã ghép cặp (máy đang dùng không nằm trong đây).
  List<PcProfile> otherPcs = [];
  String profileId = '';

  /// Số hàng của lưới: 2 (bố cục 4x2, 8 ô) hoặc 3 (4x3, 12 ô).
  int rows = 2;

  /// Các ô hai trạng thái đang ở mặt phụ, ghi theo khoá "trang:ô".
  final Set<String> flippedTiles = {};

  static const cols = 5;

  int get capacity => rows * cols;

  /// deviceId luôn tồn tại ngay từ lần chạy đầu, nên nó không chứng minh được
  /// đã ghép cặp. Vân tay chỉ có sau khi agent xác nhận, mới là dấu hiệu đúng.
  bool get isPaired => host.isNotEmpty && fingerprint.isNotEmpty;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    host = _prefs.getString(_kHost) ?? '';
    port = _prefs.getInt(_kPort) ?? 8787;
    fingerprint = _prefs.getString(_kFingerprint) ?? '';
    hostName = _prefs.getString(_kHostName) ?? '';
    rows = _prefs.getInt(_kRows) ?? 2;
    flippedTiles
      ..clear()
      ..addAll(_prefs.getStringList(_kFlipped) ?? const []);
    // Chưa chọn lần nào thì theo ngôn ngữ của điện thoại: máy tiếng Việt
    // dùng tiếng Việt, còn lại tiếng Anh.
    final savedLang = _prefs.getString(_kLang);
    lang = savedLang != null
        ? AppLang.fromCode(savedLang)
        : (PlatformDispatcher.instance.locale.languageCode == 'vi'
            ? AppLang.vi
            : AppLang.en);
    L10n.current = lang;
    themeId = _prefs.getString(_kTheme) ??
        ((_prefs.getBool(_kDark) ?? true) ? 'dark' : 'light');
    _lastDark = _prefs.getString(_kLastDark) ?? DeckPalette.dark.id;
    _lastLight = _prefs.getString(_kLastLight) ?? DeckPalette.light.id;
    accent = _prefs.getInt(_kAccent) ?? -1;
    _applyTheme();
    look = TileLook(
      flat: _prefs.getBool(_kFlatTiles) ?? false,
      names: _prefs.getBool(_kShowNames) ?? true,
    );
    highRefresh = _prefs.getBool(_kHighRefresh) ?? true;
    currentPage = 0;
    autoSwitch = _prefs.getBool(_kAutoSwitch) ?? true;
    topCollapsed = _prefs.getBool(_kTopCollapsed) ?? false;
    mediaCollapsed = _prefs.getBool(_kMediaCollapsed) ?? false;
    secondSource = _prefs.getString(_kSecondSource) ?? '';
    standby = StandbySettings.decode(_prefs.getString(_kStandby));
    mouseSpeed = _prefs.getDouble(_kMouseSpeed) ?? 1.4;
    wolMacs = _prefs.getStringList(_kWolMacs) ?? [];
    wolBroadcast = _prefs.getString(_kWolBroadcast) ?? '';
    remoteHost = _prefs.getString(_kRemoteHost) ?? '';
    final relay = (_prefs.getString(_kRelay) ?? '').split('|');
    relayHost = relay.isNotEmpty ? relay[0] : '';
    relayPort = relay.length > 1 ? int.tryParse(relay[1]) ?? 8788 : 8788;
    relayDevice = relay.length > 2 ? relay[2] : '';
    wakeKey = _prefs.getString(_kWakeKey) ?? '';
    relayEnabled = _prefs.getBool(_kRelayOn) ?? false;
    screenLevel = _prefs.getString(_kScreenLevel) ?? '';
    pcRev = _prefs.getInt(_kPcRev) ?? 0;
    templateAsked = _prefs.getBool(_kTemplateAsked) ?? false;
    otherPcs = PcProfile.decodeAll(_prefs.getString(_kProfiles));
    profileId = _prefs.getString(_kProfileId) ?? '';
    if (profileId.isEmpty) {
      profileId = _newDeviceId().substring(0, 12);
      await _prefs.setString(_kProfileId, profileId);
    }
    deviceId = _prefs.getString(_kDeviceId) ?? _newDeviceId();
    await _prefs.setString(_kDeviceId, deviceId);

    final raw = _prefs.getString(_kPages);
    // Trang mẫu dựng lúc khởi tạo, khi chưa biết ngôn ngữ. Lần chạy đầu thì
    // dựng lại cho đúng tên theo ngôn ngữ vừa đọc.
    if (raw == null) pages = DeckPage.starter();
    if (raw != null) {
      // Đọc từng trang riêng: một trang hỏng (ví dụ bản cập nhật đổi cách
      // lưu ô) không được kéo theo mất cả bố cục. Có trang đọc không được thì
      // cất nguyên bản cũ sang khoá dự phòng trước khi lần lưu sau ghi đè.
      var broken = false;
      try {
        pages = [];
        for (final e in jsonDecode(raw) as List) {
          try {
            pages.add(DeckPage.fromJson(e as Map<String, dynamic>));
          } catch (_) {
            broken = true;
          }
        }
      } catch (_) {
        broken = true;
        pages = DeckPage.starter();
      }
      if (broken) {
        debugPrint('HeDeck: bố cục đã lưu có phần đọc không được, '
            'đã cất bản gốc ở $_kPagesBackup');
        await _prefs.setString(_kPagesBackup, raw);
      }
    }
    if (pages.isEmpty) pages = DeckPage.starter();
    notifyListeners();
  }

  String _newDeviceId() {
    final rnd = Random.secure();
    return List.generate(16, (_) => rnd.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  Future<void> savePairing({
    required String host,
    required int port,
    required String deviceId,
    required String hostName,
    required String fingerprint,
  }) async {
    this.host = host;
    this.port = port;
    this.deviceId = deviceId;
    this.hostName = hostName;
    this.fingerprint = fingerprint;
    await _prefs.setString(_kHost, host);
    await _prefs.setInt(_kPort, port);
    await _prefs.setString(_kFingerprint, fingerprint);
    await _prefs.setString(_kDeviceId, deviceId);
    await _prefs.setString(_kHostName, hostName);
    notifyListeners();
  }

  /// Lưu địa chỉ mới khi tự dò lại thấy thiết bị chuyển sang IP khác.
  Future<void> updateHost(String host, int port) async {
    if (host == this.host && port == this.port) return;
    this.host = host;
    this.port = port;
    await _prefs.setString(_kHost, host);
    await _prefs.setInt(_kPort, port);
    notifyListeners();
  }

  Future<void> forgetHost() async {
    host = '';
    hostName = '';
    fingerprint = '';
    wolMacs = [];
    wolBroadcast = '';
    await _prefs.remove(_kHost);
    await _prefs.remove(_kFingerprint);
    await _prefs.remove(_kHostName);
    await _prefs.remove(_kWolMacs);
    await _prefs.remove(_kWolBroadcast);
    remoteHost = relayHost = relayDevice = wakeKey = '';
    await _prefs.remove(_kRemoteHost);
    await _prefs.remove(_kRelay);
    await _prefs.remove(_kWakeKey);
    notifyListeners();
  }

  /// Lưu thông tin agent gửi để dùng khi ở xa: lúc cần thì máy tính có thể
  /// đang tắt, không còn ai trả lời.
  Future<void> saveSession(SessionInfo info) async {
    var changed = false;
    if (info.remoteHost.isNotEmpty && info.remoteHost != remoteHost) {
      remoteHost = info.remoteHost;
      await _prefs.setString(_kRemoteHost, remoteHost);
      changed = true;
    }
    if (info.relayHost != relayHost ||
        info.relayPort != relayPort ||
        info.relayDevice != relayDevice) {
      relayHost = info.relayHost;
      relayPort = info.relayPort;
      relayDevice = info.relayDevice;
      await _prefs.setString(_kRelay, '$relayHost|$relayPort|$relayDevice');
      changed = true;
    }
    if (info.wakeKey.isNotEmpty && info.wakeKey != wakeKey) {
      wakeKey = info.wakeKey;
      await _prefs.setString(_kWakeKey, wakeKey);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  Future<void> setRelayEnabled(bool value) async {
    relayEnabled = value;
    await _prefs.setBool(_kRelayOn, value);
    notifyListeners();
  }

  Future<void> setScreenLevel(String value) async {
    screenLevel = value;
    await _prefs.setString(_kScreenLevel, value);
    notifyListeners();
  }

  /// Lưu thông tin bật máy agent gửi về. Agent không thấy card dây nào thì
  /// giữ MAC cũ — có thể người dùng đã nhập tay, đừng xoá mất.
  Future<void> saveWol(List<String> macs, String broadcast) async {
    if (macs.isEmpty) return;
    if (listEquals(macs, wolMacs) && broadcast == wolBroadcast) return;
    wolMacs = List.of(macs);
    if (broadcast.isNotEmpty) wolBroadcast = broadcast;
    await _prefs.setStringList(_kWolMacs, wolMacs);
    await _prefs.setString(_kWolBroadcast, wolBroadcast);
    notifyListeners();
  }

  /// MAC nhập tay, dùng khi agent không tự đọc được.
  Future<void> setManualMac(String mac) async {
    wolMacs = [mac, ...wolMacs.where((m) => m != mac)];
    await _prefs.setStringList(_kWolMacs, wolMacs);
    notifyListeners();
  }

  /// Đã từng dựng bố cục trên máy này chưa, hay vẫn là trang mẫu ban đầu.
  bool get hasOwnLayout => _prefs.getString(_kPages) != null;

  /// Bố cục và thiết lập gửi lên máy tính để sao lưu. iPhone (bản web) có thể
  /// mất dữ liệu: biểu tượng ngoài Màn hình chính có bộ nhớ riêng, iOS xoá dữ
  /// liệu trang lâu không mở. Có bản sao trên máy tính thì lấy lại được.
  Map<String, dynamic> backupData() => {
        'pages': pages.map((p) => p.toJson()).toList(),
        'rows': rows,
        'flipped': flippedTiles.toList(),
        'lang': lang.name,
        'dark': dark,
        'theme': themeId,
        'accent': accent,
        'flatTiles': look.flat,
        'showNames': look.names,
        'autoSwitch': autoSwitch,
        'mouseSpeed': mouseSpeed,
        'screenLevel': screenLevel,
      };

  /// Lấy lại bố cục từ bản sao trên máy tính. Bản sao hỏng thì bỏ qua
  /// (trả về false).
  Future<bool> restoreBackup(Map<String, dynamic> b) async {
    final List<DeckPage> restored;
    try {
      restored = (b['pages'] as List)
          .map((e) => DeckPage.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return false;
    }
    if (restored.isEmpty) return false;
    pages = restored;
    final r = (b['rows'] as num?)?.toInt();
    if (r == 2 || r == 3) rows = r!;
    flippedTiles
      ..clear()
      ..addAll((b['flipped'] as List? ?? const []).whereType<String>());
    if (b['lang'] is String) {
      lang = AppLang.fromCode(b['lang'] as String);
      L10n.current = lang;
    }
    if (b['theme'] is String) {
      themeId = DeckPalette.byId(b['theme'] as String).id;
    } else if (b['dark'] is bool && b['dark'] != dark) {
      // Bản sao của app cũ: chỉ biết sáng hay tối.
      themeId = b['dark'] == true ? _lastDark : _lastLight;
    }
    accent = (b['accent'] as num?)?.toInt() ?? accent;
    look = TileLook(
      flat: b['flatTiles'] is bool ? b['flatTiles'] as bool : look.flat,
      names: b['showNames'] is bool ? b['showNames'] as bool : look.names,
    );
    _applyTheme();
    if (b['autoSwitch'] is bool) autoSwitch = b['autoSwitch'] as bool;
    final speed = (b['mouseSpeed'] as num?)?.toDouble();
    if (speed != null) mouseSpeed = speed;
    if (b['screenLevel'] is String) screenLevel = b['screenLevel'] as String;
    await _prefs.setInt(_kRows, rows);
    await _prefs.setStringList(_kFlipped, flippedTiles.toList());
    await _prefs.setString(_kLang, lang.name);
    await _saveLook();
    await _prefs.setBool(_kAutoSwitch, autoSwitch);
    await _prefs.setDouble(_kMouseSpeed, mouseSpeed);
    await _prefs.setString(_kScreenLevel, screenLevel);
    await _persistPages();
    return true;
  }

  /// Nhận bố cục sửa trên máy tính (trang /bo-cuc). [rev] tăng mỗi lần lưu
  /// bên đó; đã nhận rồi thì thôi.
  Future<bool> applyPcLayout(Map<String, dynamic> data, int rev) async {
    if (rev <= pcRev) return false;
    // Trang đó chỉ sửa ô và trang. Phần còn lại trong gói là bản chụp lúc mở
    // trang sửa: lấy theo thì chủ đề, ngôn ngữ vừa đổi trên điện thoại bị lùi.
    final ok = await restoreBackup({
      'pages': data['pages'],
      'rows': data['rows'],
      'flipped': data['flipped'],
    });
    pcRev = rev;
    await _prefs.setInt(_kPcRev, rev);
    return ok;
  }

  Future<void> setTemplateAsked() async {
    templateAsked = true;
    await _prefs.setBool(_kTemplateAsked, true);
  }

  /// Thay cả bố cục (bố cục mẫu, nhập từ tệp). Trạng thái lật cũ bỏ hết.
  Future<void> replacePages(List<DeckPage> next, {int? rows}) async {
    if (next.isEmpty) return;
    pages = List.of(next);
    if (rows == 2 || rows == 3) {
      this.rows = rows!;
      await _prefs.setInt(_kRows, rows);
    }
    flippedTiles.clear();
    await _prefs.setStringList(_kFlipped, const []);
    await _persistPages();
  }

  /// Thêm trang vào cuối (bố cục mẫu khi đã có bố cục riêng).
  Future<void> addPages(List<DeckPage> more) async {
    pages.addAll(more);
    await _persistPages();
  }

  /// Đặt lại một trang ở đúng chỗ cũ (hoàn tác xoá trang).
  Future<void> insertPage(int index, DeckPage page) async {
    pages.insert(index.clamp(0, pages.length), page);
    await _persistPages();
  }

  /// Kéo-thả: đổi chỗ hai ô trong trang, trạng thái lật đi theo ô.
  Future<void> swapTiles(int pageIndex, int a, int b) async {
    if (a == b) return;
    pages[pageIndex] = pages[pageIndex].swap(a, b);
    _swapFlip('$pageIndex:$a', '$pageIndex:$b');
    await _prefs.setStringList(_kFlipped, flippedTiles.toList());
    await _persistPages();
  }

  /// Kéo một ô sang trang khác: vào chỗ trống đầu tiên. false nếu trang đó
  /// đã đầy.
  Future<bool> moveToPage(int fromPage, int slot, int toPage) async {
    if (fromPage == toPage) return false;
    final target = pages[toPage].firstEmptySlot(capacity);
    if (target < 0) return false;
    final tile = pages[fromPage].tiles[slot];
    pages[toPage] = pages[toPage].withTile(target, tile);
    pages[fromPage] = pages[fromPage].withTile(slot, DeckTile.empty);
    if (flippedTiles.remove('$fromPage:$slot')) {
      flippedTiles.add('$toPage:$target');
    }
    await _prefs.setStringList(_kFlipped, flippedTiles.toList());
    await _persistPages();
    return true;
  }

  /// Sửa một ô con trong thư mục.
  Future<void> setChild(int pageIndex, int slot, int child, DeckTile tile) async {
    final folder = pages[pageIndex].tiles[slot];
    pages[pageIndex] =
        pages[pageIndex].withTile(slot, folder.withChild(child, tile));
    flippedTiles.remove('$pageIndex:$slot/$child');
    await _prefs.setStringList(_kFlipped, flippedTiles.toList());
    await _persistPages();
  }

  /// Đổi chỗ hai ô con trong thư mục.
  Future<void> swapChildren(int pageIndex, int slot, int a, int b) async {
    if (a == b) return;
    final folder = pages[pageIndex].tiles[slot];
    final x = folder.child(a), y = folder.child(b);
    pages[pageIndex] = pages[pageIndex]
        .withTile(slot, folder.withChild(a, y).withChild(b, x));
    _swapFlip('$pageIndex:$slot/$a', '$pageIndex:$slot/$b');
    await _prefs.setStringList(_kFlipped, flippedTiles.toList());
    await _persistPages();
  }

  void _swapFlip(String a, String b) {
    final fa = flippedTiles.remove(a), fb = flippedTiles.remove(b);
    if (fa) flippedTiles.add(b);
    if (fb) flippedTiles.add(a);
  }

  bool isFlippedKey(String key) => flippedTiles.contains(key);

  Future<bool> toggleFlipKey(String key) async {
    final now = !flippedTiles.contains(key);
    if (now) {
      flippedTiles.add(key);
    } else {
      flippedTiles.remove(key);
    }
    await _prefs.setStringList(_kFlipped, flippedTiles.toList());
    notifyListeners();
    return now;
  }

  // ------------------------------------------------------- nhiều máy tính

  /// Cất mọi khoá của máy tính đang dùng thành một hồ sơ.
  PcProfile _snapshot() => PcProfile(
        id: profileId,
        name: hostName.isEmpty ? host : hostName,
        data: {
          for (final k in pcKeys)
            if (_prefs.get(k) != null) k: _prefs.get(k),
        },
      );

  Future<void> _writeSnapshot(PcProfile p) async {
    for (final k in pcKeys) {
      final v = p.data[k];
      if (v == null) {
        await _prefs.remove(k);
      } else if (v is bool) {
        await _prefs.setBool(k, v);
      } else if (v is int) {
        await _prefs.setInt(k, v);
      } else if (v is double) {
        await _prefs.setDouble(k, v);
      } else if (v is List) {
        await _prefs.setStringList(k, v.map((e) => '$e').toList());
      } else {
        await _prefs.setString(k, '$v');
      }
    }
  }

  Future<void> _saveProfiles() =>
      _prefs.setString(_kProfiles, PcProfile.encodeAll(otherPcs));

  /// Đổi sang máy tính khác đã ghép cặp. Gọi khi đã ngắt kết nối.
  Future<void> switchPc(String id) async {
    final target = otherPcs.where((p) => p.id == id).firstOrNull;
    if (target == null) return;
    final current = _snapshot();
    otherPcs = [
      for (final p in otherPcs)
        if (p.id != id) p,
      if (isPaired) current,
    ];
    await _saveProfiles();
    await _writeSnapshot(target);
    await load();
  }

  /// Ghép thêm một máy tính: cất máy đang dùng đi, bắt đầu như mới (màn hình
  /// ghép cặp hiện ra). Bố cục của máy cũ vẫn còn, đổi lại là thấy.
  Future<void> addPc() async {
    if (isPaired) {
      otherPcs = [...otherPcs.where((p) => p.id != profileId), _snapshot()];
      await _saveProfiles();
    }
    await _writeSnapshot(const PcProfile(id: '', name: '', data: {}));
    flippedTiles.clear();
    await load();
  }

  /// Bỏ một máy khỏi danh sách (máy đang dùng thì xoá bằng "Quên thiết bị").
  Future<void> removePc(String id) async {
    otherPcs = otherPcs.where((p) => p.id != id).toList();
    await _saveProfiles();
    notifyListeners();
  }

  Future<void> _persistPages() async {
    await _prefs.setString(
      _kPages,
      jsonEncode(pages.map((p) => p.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> setTile(int pageIndex, int slot, DeckTile tile) async {
    pages[pageIndex] = pages[pageIndex].withTile(slot, tile);
    // Sửa ô thì bỏ trạng thái lật cũ, tránh ô mới hiện nhầm mặt phụ.
    flippedTiles.remove('$pageIndex:$slot');
    await _prefs.setStringList(_kFlipped, flippedTiles.toList());
    await _persistPages();
  }

  bool isFlipped(int page, int slot) => flippedTiles.contains('$page:$slot');

  /// Lật ô hai trạng thái. Trạng thái được giữ lại sau khi đóng app, vì mic
  /// vẫn đang tắt dù bạn có mở app hay không.
  Future<bool> toggleFlip(int page, int slot) async {
    final key = '$page:$slot';
    final now = !flippedTiles.contains(key);
    if (now) {
      flippedTiles.add(key);
    } else {
      flippedTiles.remove(key);
    }
    await _prefs.setStringList(_kFlipped, flippedTiles.toList());
    notifyListeners();
    return now;
  }

  Future<void> clearFlip(int page, int slot) async {
    if (flippedTiles.remove('$page:$slot')) {
      await _prefs.setStringList(_kFlipped, flippedTiles.toList());
      notifyListeners();
    }
  }

  /// Đổi ngôn ngữ. Giao diện tự dựng lại theo `lang` (xem SplashScreen).
  Future<void> setLang(AppLang value) async {
    if (value == lang) return;
    lang = value;
    L10n.current = value;
    await _prefs.setString(_kLang, value.name);
    notifyListeners();
  }

  void _applyTheme() {
    final p = DeckPalette.byId(themeId);
    themeId = p.id;
    p.isDark ? _lastDark = p.id : _lastLight = p.id;
    DeckColors.use(p.withAccent(accent));
  }

  Future<void> _saveLook() async {
    await _prefs.setBool(_kDark, dark);
    await _prefs.setString(_kTheme, themeId);
    await _prefs.setString(_kLastDark, _lastDark);
    await _prefs.setString(_kLastLight, _lastLight);
    await _prefs.setInt(_kAccent, accent);
    await _prefs.setBool(_kFlatTiles, look.flat);
    await _prefs.setBool(_kShowNames, look.names);
  }

  /// Đổi chủ đề hoặc màu nhấn. Giao diện tự dựng lại theo [themeKey] (xem
  /// DeckApp và SplashScreen).
  Future<void> setTheme({String? id, int? accent}) async {
    themeId = id ?? themeId;
    this.accent = accent ?? this.accent;
    _applyTheme();
    notifyListeners();
    await _saveLook();
  }

  /// Nút trượt sáng/tối: về chủ đề sáng (hoặc tối) dùng gần nhất.
  Future<void> setDark(bool value) async {
    if (value == dark) return;
    await setTheme(id: value ? _lastDark : _lastLight);
  }

  Future<void> setLook(TileLook value) async {
    look = value;
    notifyListeners();
    await _saveLook();
  }

  Future<void> setHighRefresh(bool value) async {
    highRefresh = value;
    notifyListeners();
    await _prefs.setBool(_kHighRefresh, value);
  }

  /// Đặt hình nền cho một trang, hoặc mọi trang nếu [index] là null.
  Future<void> setWallpaper(int? index, String wallpaper, int dim) async {
    for (var i = 0; i < pages.length; i++) {
      if (index == null || index == i) {
        pages[i] = pages[i].withWallpaper(wallpaper, dim);
      }
    }
    await _persistPages();
  }

  /// Ảnh riêng đang được dùng ở bất cứ đâu, kể cả bố cục của máy tính khác.
  Set<String> get allImageKeys => {
        ...imageKeysOf(pages),
        for (final pc in otherPcs)
          for (final m in RegExp(r'img:([0-9a-f]{32})')
              .allMatches('${pc.data[_kPages] ?? ''}'))
            m.group(1)!,
      };

  Future<void> setAutoSwitch(bool value) async {
    autoSwitch = value;
    await _prefs.setBool(_kAutoSwitch, value);
    notifyListeners();
  }

  Future<void> setTopCollapsed(bool value) async {
    topCollapsed = value;
    notifyListeners();
    await _prefs.setBool(_kTopCollapsed, value);
  }

  Future<void> setStandby(StandbySettings value) async {
    standby = value;
    notifyListeners();
    await _prefs.setString(_kStandby, value.encode());
  }

  Future<void> setSecondSource(String value) async {
    secondSource = value;
    await _prefs.setString(_kSecondSource, value);
  }

  Future<void> setMediaCollapsed(bool value) async {
    mediaCollapsed = value;
    notifyListeners();
    await _prefs.setBool(_kMediaCollapsed, value);
  }

  Future<void> setMouseSpeed(double value) async {
    mouseSpeed = value;
    await _prefs.setDouble(_kMouseSpeed, value);
    notifyListeners();
  }

  /// Gắn trang với app/desktop. Chỉ một trang được làm trang desktop: chọn
  /// trang mới thì trang cũ tự bỏ, khỏi phải đoán trang nào thắng.
  Future<void> setPageAuto(int index, List<String> apps, bool desktop) async {
    for (var i = 0; i < pages.length; i++) {
      if (i == index) {
        pages[i] = pages[i].withAuto(apps, desktop);
      } else if (desktop && pages[i].autoDesktop) {
        pages[i] = pages[i].withAuto(pages[i].autoApps, false);
      }
    }
    await _persistPages();
  }

  /// Trang cần nhảy tới khi app ở trước thay đổi, -1 nếu không trang nào.
  int pageForForeground(List<String> appIds, bool desktop) {
    if (desktop) return pages.indexWhere((p) => p.autoDesktop);
    for (final id in appIds) {
      final i = pages.indexWhere((p) => p.autoApps.contains(id));
      if (i >= 0) return i;
    }
    return -1;
  }

  Future<void> setRows(int value) async {
    if (value != 2 && value != 3) return;
    rows = value;
    await _prefs.setInt(_kRows, value);
    notifyListeners();
  }

  /// Tìm chỗ trống kế tiếp kể từ trang đang xem. Nếu mọi trang đã đầy thì tạo
  /// trang mới. Trả về (chỉ số trang, chỉ số ô).
  Future<(int, int)> nextFreeSlot(int fromPage) async {
    for (var i = 0; i < pages.length; i++) {
      final index = (fromPage + i) % pages.length;
      final slot = pages[index].firstEmptySlot(capacity);
      if (slot >= 0) return (index, slot);
    }
    await addPage();
    return (pages.length - 1, 0);
  }

  Future<void> addPage() async {
    pages.add(DeckPage(name: t('Trang {0}', [pages.length + 1])));
    await _persistPages();
  }

  Future<void> renamePage(int index, String name) async {
    pages[index] = pages[index].rename(name);
    await _persistPages();
  }

  Future<void> removePage(int index) async {
    if (pages.length <= 1) return;
    pages.removeAt(index);
    await _persistPages();
  }
}

/// Thiết lập màn hình chờ.
class StandbySettings {
  /// 0 số lớn, 1 kim + lịch, 2 ban đêm, 3 đồng hồ + máy tính.
  final int style;

  /// Chỉ số trong bảng màu chữ của màn hình chờ.
  final int color;
  final bool h24, seconds, date;

  /// Tự vào màn hình chờ sau bấy nhiêu phút không chạm (0: tắt). Trên
  /// Android chỉ khi đang sạc.
  final int autoMinutes;

  /// 22:00–6:00 tự chuyển sang chữ đỏ mờ.
  final bool night;

  const StandbySettings({
    this.style = 0,
    this.color = 0,
    this.h24 = true,
    this.seconds = false,
    this.date = true,
    this.autoMinutes = 0,
    this.night = true,
  });

  static const autoChoices = [0, 2, 5, 15];

  StandbySettings copyWith({
    int? style,
    int? color,
    bool? h24,
    bool? seconds,
    bool? date,
    int? autoMinutes,
    bool? night,
  }) =>
      StandbySettings(
        style: style ?? this.style,
        color: color ?? this.color,
        h24: h24 ?? this.h24,
        seconds: seconds ?? this.seconds,
        date: date ?? this.date,
        autoMinutes: autoMinutes ?? this.autoMinutes,
        night: night ?? this.night,
      );

  String encode() => jsonEncode({
        'style': style,
        'color': color,
        'h24': h24,
        'seconds': seconds,
        'date': date,
        'auto': autoMinutes,
        'night': night,
      });

  static StandbySettings decode(String? raw) {
    if (raw == null || raw.isEmpty) return const StandbySettings();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      int i(String k, int d, int max) =>
          ((j[k] as num?)?.toInt() ?? d).clamp(0, max);
      bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      final auto = (j['auto'] as num?)?.toInt() ?? 0;
      return StandbySettings(
        style: i('style', 0, 3),
        color: i('color', 0, 5),
        h24: b('h24', true),
        seconds: b('seconds', false),
        date: b('date', true),
        autoMinutes: autoChoices.contains(auto) ? auto : 0,
        night: b('night', true),
      );
    } catch (_) {
      return const StandbySettings();
    }
  }
}


/// Một máy tính đã ghép cặp nhưng không phải máy đang dùng: các khoá cấu
/// hình của nó (địa chỉ, khoá ghép cặp, bố cục...) cất nguyên trong [data].
class PcProfile {
  final String id;
  final String name;
  final Map<String, Object?> data;

  const PcProfile({required this.id, required this.name, required this.data});

  int get pageCount {
    try {
      return (jsonDecode(data['deck.pages'] as String? ?? '[]') as List).length;
    } catch (_) {
      return 0;
    }
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'data': data};

  static String encodeAll(List<PcProfile> list) =>
      jsonEncode(list.map((p) => p.toJson()).toList());

  static List<PcProfile> decodeAll(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          PcProfile(
            id: '${e['id']}',
            name: '${e['name'] ?? ''}',
            data: ((e['data'] as Map?) ?? const {}).cast<String, Object?>(),
          ),
      ];
    } catch (_) {
      return [];
    }
  }
}
