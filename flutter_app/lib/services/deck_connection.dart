import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../models/perf.dart';
import 'device_identity.dart';
import 'discovery.dart';
import 'image_store.dart';
import 'platform/blob_store_io.dart'
    if (dart.library.js_interop) 'platform/blob_store_web.dart';
import 'platform/socket_io.dart'
    if (dart.library.js_interop) 'platform/socket_web.dart';
import 'wake_on_lan.dart';

enum ConnState {
  offline,
  connecting,
  online,
  failed,

  /// Agent không nhận ra thiết bị này nữa. Thử lại bao nhiêu lần cũng vô ích,
  /// phải ghép cặp lại — nên trạng thái này tách riêng khỏi `failed`.
  needsPairing,
}

class PairResult {
  final String deviceId;
  final String hostName;
  final String fingerprint;
  PairResult(this.deviceId, this.hostName, this.fingerprint);
}

/// Thông tin agent gửi để điện thoại dùng khi ra khỏi mạng nhà.
class SessionInfo {
  /// Địa chỉ Tailscale của máy tính, rỗng nếu máy chưa cài Tailscale.
  final String remoteHost;
  final String relayHost;
  final int relayPort;
  final String relayDevice;
  final String wakeKey;

  const SessionInfo({
    this.remoteHost = '',
    this.relayHost = '',
    this.relayPort = 8788,
    this.relayDevice = '',
    this.wakeKey = '',
  });

  factory SessionInfo.fromJson(Map<String, dynamic> j) {
    final remote = (j['remote'] as Map?) ?? const {};
    final relay = (j['relay'] as Map?) ?? const {};
    return SessionInfo(
      remoteHost: '${remote['ip'] ?? ''}',
      relayHost: '${relay['ip'] ?? ''}',
      relayPort: (relay['port'] as num?)?.toInt() ?? 8788,
      relayDevice: '${relay['device'] ?? ''}',
      wakeKey: '${j['wake_key'] ?? ''}',
    );
  }
}

/// Một khung hình màn hình máy tính, đã giải mã sẵn thành ảnh để vẽ.
/// [image] giữ nguyên đối tượng khi màn hình không đổi (chỉ con trỏ mới).
class ScreenFrame {
  final ui.Image? image;
  final int screenW, screenH;
  final int cursorX, cursorY;

  /// Vùng màn hình trong ảnh (pixel màn hình). Không phóng to thì là cả màn.
  final int cropX, cropY, cropW, cropH;

  /// Loại con trỏ Windows: 0 ẩn, 1 mũi tên, 2 chữ I, 3 bàn tay, 4 chờ,
  /// 5 mũi tên + chờ, 6 chữ thập, 7 kéo 4 hướng, 8 ngang, 9 dọc,
  /// 10 chéo ↘, 11 chéo ↗, 12 cấm.
  final int cursorKind;

  const ScreenFrame(
      this.image,
      this.screenW,
      this.screenH,
      this.cursorX,
      this.cursorY,
      this.cropX,
      this.cropY,
      this.cropW,
      this.cropH,
      this.cursorKind);

  ScreenFrame withImage(ui.Image? image) => ScreenFrame(image, screenW, screenH,
      cursorX, cursorY, cropX, cropY, cropW, cropH, cursorKind);
}

/// Một mảnh ảnh (phần màn hình vừa đổi) trong gói HDS3.
class ScreenTile {
  final int x, y, w, h;
  final Uint8List jpeg;
  const ScreenTile(this.x, this.y, this.w, this.h, this.jpeg);
}

/// Gói khung hình agent gửi (xem agent/screen.py), chưa giải mã ảnh.
class ScreenPacket {
  /// Phần đầu: kích thước, con trỏ, vùng cắt. Ảnh để trống.
  final ScreenFrame meta;

  /// Cỡ ảnh đầy đủ (pixel ảnh gửi đi). 0 nghĩa là màn hình không đổi.
  final int imageW, imageH;

  /// Cả ảnh (HDS1/HDS2), hoặc null.
  final Uint8List? jpeg;

  /// Các mảnh vừa đổi (HDS3), hoặc null.
  final List<ScreenTile>? tiles;

  const ScreenPacket(
      this.meta, this.imageW, this.imageH, this.jpeg, this.tiles);

  /// Đọc gói nhị phân. Hiểu cả bản cũ HDS1, HDS2.
  static ScreenPacket? parse(Uint8List b) {
    if (b.length < 16) return null;
    final magic = String.fromCharCodes(b.sublist(0, 4));
    final d = ByteData.sublistView(b);
    final fw = d.getUint16(4), fh = d.getUint16(6);
    final sw = d.getUint16(8), sh = d.getUint16(10);
    final cx = d.getInt16(12), cy = d.getInt16(14);
    // Chép ra mảng riêng: bộ giải mã ảnh của bản web đọc sai khi ảnh chỉ
    // là một đoạn giữa của gói tin.
    if (magic == 'HDS1') {
      return ScreenPacket(ScreenFrame(null, sw, sh, cx, cy, 0, 0, sw, sh, 1),
          fw, fh, b.length > 16 ? b.sublist(16) : null, null);
    }
    if ((magic != 'HDS2' && magic != 'HDS3') || b.length < 25) return null;
    final meta = ScreenFrame(null, sw, sh, cx, cy, d.getUint16(16),
        d.getUint16(18), d.getUint16(20), d.getUint16(22), b[24]);
    if (magic == 'HDS2') {
      return ScreenPacket(
          meta, fw, fh, b.length > 25 ? b.sublist(25) : null, null);
    }
    if (b.length < 27) return null;
    final count = d.getUint16(25);
    var off = 27;
    final tiles = <ScreenTile>[];
    for (var i = 0; i < count; i++) {
      if (off + 12 > b.length) return null;
      final len = d.getUint32(off + 8);
      if (off + 12 + len > b.length) return null;
      tiles.add(ScreenTile(
          d.getUint16(off),
          d.getUint16(off + 2),
          d.getUint16(off + 4),
          d.getUint16(off + 6),
          b.sublist(off + 12, off + 12 + len)));
      off += 12 + len;
    }
    return ScreenPacket(meta, fw, fh, null, tiles);
  }
}

/// Bài đang phát trên máy tính (màn hình chờ). [supported] false: agent
/// cũ hoặc máy tính không đọc được — chỉ hiện nút điều khiển.
class NowPlaying {
  final bool supported;
  final String title, artist, app;
  final bool playing;

  /// Âm lượng chung 0..100, null nếu không đọc được.
  final int? volume;
  final bool muted;

  /// Ảnh bìa (JPEG nhỏ) nếu app phát nhạc có, để hiện trên ô nhạc.
  final Uint8List? art;

  const NowPlaying({
    this.supported = false,
    this.title = '',
    this.artist = '',
    this.app = '',
    this.playing = false,
    this.volume,
    this.muted = false,
    this.art,
  });

  bool get hasTrack => title.isNotEmpty;

  /// [previous]: bản trước, để khỏi giải mã lại ảnh bìa khi không đổi.
  factory NowPlaying.fromJson(Map<String, dynamic> j,
      [NowPlaying? previous, String? previousArt]) {
    final raw = j['art'];
    Uint8List? art;
    if (raw is String && raw.isNotEmpty) {
      if (raw == previousArt && previous?.art != null) {
        art = previous!.art;
      } else {
        try {
          art = base64Decode(raw);
        } catch (_) {}
      }
    }
    return NowPlaying(
      supported: j['ok'] == true,
      title: '${j['title'] ?? ''}',
      artist: '${j['artist'] ?? ''}',
      app: '${j['app'] ?? ''}',
      playing: j['playing'] == true,
      volume: (j['volume'] as num?)?.round(),
      muted: j['muted'] == true,
      art: art,
    );
  }
}

/// Trạng thái Windows cho các ô hệ thống: mic, loa/tai nghe, độ sáng, chủ đề.
class SystemState {
  final bool? micMuted;
  final bool? dark;
  final int? brightness;

  /// (id, tên, đang là loa mặc định).
  final List<(String, String, bool)> outputs;

  const SystemState({this.micMuted, this.dark, this.brightness,
      this.outputs = const []});

  String get currentOutput =>
      outputs.where((o) => o.$3).map((o) => o.$2).firstOrNull ?? '';

  factory SystemState.fromJson(Map<String, dynamic> j) => SystemState(
        micMuted: j['mic_muted'] as bool?,
        dark: j['dark'] as bool?,
        brightness: (j['brightness'] as num?)?.round(),
        outputs: [
          for (final o in (j['outputs'] as List? ?? const []))
            if (o is Map)
              ('${o['id']}', '${o['name'] ?? ''}', o['default'] == true),
        ],
      );
}

/// Trạng thái OBS do agent đọc qua obs-websocket.
class ObsState {
  final bool connected;
  final List<String> scenes;
  final String scene;
  final bool streaming, recording;
  final int streamTime, recordTime;

  /// Tên nguồn âm thanh → đang tắt tiếng.
  final Map<String, bool> inputs;

  /// "cảnh|nguồn" → đang hiện.
  final Map<String, bool> items;
  final String error;
  final String host;
  final int port;
  final bool hasPassword;

  const ObsState({
    this.connected = false,
    this.scenes = const [],
    this.scene = '',
    this.streaming = false,
    this.recording = false,
    this.streamTime = 0,
    this.recordTime = 0,
    this.inputs = const {},
    this.items = const {},
    this.error = '',
    this.host = '127.0.0.1',
    this.port = 4455,
    this.hasPassword = false,
  });

  factory ObsState.fromJson(Map<String, dynamic> j) => ObsState(
        connected: j['connected'] == true,
        scenes: (j['scenes'] as List? ?? const []).map((e) => '$e').toList(),
        scene: '${j['scene'] ?? ''}',
        streaming: j['streaming'] == true,
        recording: j['recording'] == true,
        streamTime: (j['stream_time'] as num?)?.toInt() ?? 0,
        recordTime: (j['record_time'] as num?)?.toInt() ?? 0,
        inputs: ((j['inputs'] as Map?) ?? const {})
            .map((k, v) => MapEntry('$k', v == true)),
        items: ((j['items'] as Map?) ?? const {})
            .map((k, v) => MapEntry('$k', v == true)),
        error: '${j['error'] ?? ''}',
        host: '${j['host'] ?? '127.0.0.1'}',
        port: (j['port'] as num?)?.toInt() ?? 4455,
        hasPassword: j['has_password'] == true,
      );
}

/// Trạng thái một lệnh plugin: chữ hiện dưới ô, và ô có đang sáng không.
class PluginState {
  final String label;
  final bool active;
  const PluginState(this.label, this.active);

  /// Agent gửi {"label": …, "active": …}. Nhận cả dạng chữ trơn cho chắc.
  static PluginState? parse(Object? raw) {
    if (raw is Map) {
      return PluginState('${raw['label'] ?? ''}', raw['active'] == true);
    }
    if (raw == null || '$raw'.isEmpty) return null;
    final text = '$raw';
    final on = const {'on', 'true', '1', 'bật'}.contains(text.toLowerCase());
    final off = const {'off', 'false', '0', 'tắt'}.contains(text.toLowerCase());
    return PluginState(on || off ? '' : text, on);
  }

  @override
  bool operator ==(Object other) =>
      other is PluginState && other.label == label && other.active == active;

  @override
  int get hashCode => Object.hash(label, active);
}

/// Một lệnh của plugin Python trên máy tính.
class PluginAction {
  final String plugin, pluginName, id, label, icon;
  final bool hasState;

  const PluginAction(this.plugin, this.pluginName, this.id, this.label,
      this.icon, this.hasState);
}

/// Một tệp bố cục trong thư mục Tài liệu\HeDeck của máy tính.
class LayoutFile {
  final String name, file;
  final int time;
  const LayoutFile(this.name, this.file, this.time);
}

/// Một màn hình Windows chọn được cho chế độ màn hình phụ.
class ScreenMonitor {
  final int id;
  final String name;
  final int width, height;
  final bool primary, virtual;

  const ScreenMonitor(
      this.id, this.name, this.width, this.height, this.primary, this.virtual);

  factory ScreenMonitor.fromJson(Map<String, dynamic> j) => ScreenMonitor(
        (j['id'] as num?)?.toInt() ?? 0,
        '${j['name'] ?? ''}',
        (j['w'] as num?)?.toInt() ?? 0,
        (j['h'] as num?)?.toInt() ?? 0,
        j['primary'] == true,
        j['virtual'] == true,
      );
}

/// Một cửa sổ chọn được cho chế độ màn hình phụ.
class ScreenWindow {
  final int id;
  final String title, exe;

  const ScreenWindow(this.id, this.title, this.exe);

  factory ScreenWindow.fromJson(Map<String, dynamic> j) => ScreenWindow(
      (j['id'] as num?)?.toInt() ?? 0,
      '${j['title'] ?? ''}',
      '${j['exe'] ?? ''}');
}

class ScreenSources {
  final List<ScreenMonitor> monitors;
  final List<ScreenWindow> windows;

  /// Máy tính đã cài driver màn hình mở rộng (Parsec VDD) chưa.
  final bool vddInstalled;
  const ScreenSources(this.monitors, this.windows, this.vddInstalled);
}

/// Kết quả xin màn hình mở rộng: state là on, missing (chưa cài driver),
/// installing hoặc error.
class VddReply {
  final String state;
  final int monitor;
  final int width, height;
  final String message;
  const VddReply(this.state,
      {this.monitor = -1, this.width = 0, this.height = 0, this.message = ''});
}

/// Kênh liên lạc duy nhất tới agent trên thiết bị.
class DeckConnection extends ChangeNotifier {
  DeckConnection(this.identity) {
    images.fetch = _fetchImage;
  }

  WebSocketChannel? _ch;
  StreamSubscription? _sub;
  Timer? _ping;
  Timer? _retry;
  Timer? _catalogPoll;

  ConnState state = ConnState.offline;
  String? lastError;

  /// Độ trễ, đo 5 giây một lần. Tách khỏi notifyListeners: chỉ con số nhỏ ở
  /// thanh trên đổi, không việc gì vẽ lại cả lưới ô.
  final latency = ValueNotifier<int?>(null);
  int? get latencyMs => latency.value;
  String hostName = '';

  /// Phiên bản agent báo lúc kết nối. 0 nghĩa là agent quá cũ, chưa biết
  /// báo phiên bản.
  int agentVersion = 0;

  /// Bản app này cần agent tối thiểu bản này: đánh số cửa sổ, thêm từ cửa
  /// sổ đang mở, ô chế độ, quét game từ launcher.
  static const minAgentVersion = 6;

  /// Đã kết nối nhưng agent trên thiết bị vẫn chạy code cũ — thường do pull
  /// code xong mà chưa tắt cửa sổ agent đi chạy lại.
  bool get agentOutdated => isOnline && agentVersion < minAgentVersion;

  Map<String, AppStatus> statuses = {};

  /// App đang ở trước trên thiết bị (mọi ô app khớp với nó), và có đang ở
  /// màn hình desktop không. Dùng để tự đổi trang.
  List<String> foregroundApps = const [];
  bool foregroundDesktop = false;

  /// Lần đo hiệu năng mới nhất (mỗi giây một lần, khi có nơi cần). Tách khỏi
  /// notifyListeners như bài đang phát.
  final perfLive = ValueNotifier<PerfSample?>(null);
  PerfSample? get perf => perfLive.value;
  set perf(PerfSample? v) => perfLive.value = v;

  /// Vài chục số đo gần nhất theo từng số liệu, cho đường biểu đồ nhỏ trên ô.
  final Map<String, List<double>> perfHistory = {};
  static const perfHistoryLength = 40;
  bool _perfWanted = false;

  /// Bài đang phát (màn hình chờ đang mở mới có). Tách riêng khỏi
  /// notifyListeners để không dựng lại cả app mỗi lần đổi bài.
  final nowPlaying = ValueNotifier<NowPlaying?>(null);
  bool _nowPlayingWanted = false;

  /// Agent từ bản này mới gửi được tên bài đang phát.
  static const nowPlayingAgentVersion = 11;

  /// Agent từ bản này mới có các ô mới: hệ thống, OBS, web, đoạn văn, số
  /// liệu, plugin; ghi macro; lưu bố cục vào máy tính.
  static const tilesAgentVersion = 12;

  bool get hasNewTiles => agentVersion >= tilesAgentVersion;

  String? _lastArt;

  /// Ai đang cần agent gửi gì: tên lệnh theo dõi → những nơi đang cần. Hết
  /// nơi cần thì mới báo agent thôi gửi (màn hình chờ và ô số liệu cùng
  /// cần số đo hiệu năng chẳng hạn).
  final Map<String, Set<String>> _watchers = {};

  /// Trạng thái cho ô hệ thống / ô OBS. Tách khỏi notifyListeners.
  final system = ValueNotifier<SystemState?>(null);
  final obs = ValueNotifier<ObsState?>(null);

  /// Trạng thái từng lệnh plugin, theo khoá "plugin|lệnh".
  final pluginStates = ValueNotifier<Map<String, PluginState>>(const {});

  /// Ảnh người dùng tự chọn cho ô và hình nền; máy tính giữ bản sao.
  final images = ImageStore();
  final Map<String, Completer<Uint8List?>> _blobReqs = {};

  /// Agent từ bản này gửi icon theo mã và giữ bản sao ảnh riêng.
  static const iconKeysAgentVersion = 13;
  bool get hasIconKeys => agentVersion >= iconKeysAgentVersion;

  /// Icon đã có trong bộ nhớ, theo mã.
  final Map<String, Uint8List> _icons = {};

  /// Gói trạng thái lần trước, để bỏ qua gói giống hệt mà khỏi phải đọc.
  String? _lastStatus;

  /// Câu ngắn agent gửi để báo kết quả (đổi loa, lưu bố cục...) và lỗi
  /// không làm mất kết nối. Màn hình đang mở hiện thành snackbar.
  final toasts = StreamController<String>.broadcast();

  /// Bố cục vừa sửa trên máy tính (trang /bo-cuc), gửi sang ngay.
  void Function(Map<String, dynamic> data, int rev)? onLayoutPush;

  /// Chờ trả lời theo loại tin nhắn: 'macro_recorded', 'layout_list'...
  final Map<String, Completer<Map<String, dynamic>>> _asks = {};

  /// Gọi mỗi lần có số đo mới, để màn hình Hiệu năng cộng vào biểu đồ.
  void Function(PerfSample sample)? onPerf;

  /// Agent đang quét Start Menu. Danh mục sẽ tự đến khi xong.
  bool catalogLoading = false;

  /// Số lần đã hỏi lại danh mục mà vẫn chưa có. Dùng để biết khi nào nên
  /// nhắc người dùng xem cửa sổ agent.
  int catalogPolls = 0;

  bool get catalogStuck => catalogLoading && catalogPolls >= 7;

  /// App vừa được bấm mở, đang chờ cửa sổ xuất hiện. Ô sẽ viền tím.
  final Map<String, Timer> _pending = {};

  /// Sau ngần này mà agent chưa báo app có cửa sổ thì bỏ trạng thái chờ.
  static const pendingTimeout = Duration(seconds: 15);
  List<RemoteApp> catalog = [];
  Map<String, RemoteApp> catalogById = {};

  final DeviceIdentity identity;

  String _host = '';
  int _port = 8787;
  String _deviceId = '';

  /// Gọi khi tự dò lại thấy thiết bị ở địa chỉ IP mới, để lưu lại.
  void Function(String host, int port)? onHostChanged;

  /// Thông tin bật máy agent gửi lúc kết nối. Null khi chưa kết nối lần nào,
  /// hoặc agent bản cũ chưa biết Wake-on-LAN.
  WolInfo? wol;

  /// Gọi mỗi khi agent gửi thông tin bật máy, để lưu lại dùng lúc máy tắt.
  void Function(WolInfo info)? onWolInfo;

  /// Địa chỉ Tailscale của máy tính: không tới được địa chỉ trong mạng nhà
  /// thì thử đường này — tức là đang ở ngoài, đi qua Internet.
  String remoteHost = '';

  /// Kết nối hiện tại đi qua Tailscale (đang ở xa) chứ không qua Wi-Fi nhà.
  bool viaRemote = false;

  /// Lần trước vào được bằng đường nào thì lần sau thử đường đó trước, đỡ
  /// phải chờ đường kia hết giờ.
  bool _preferRemote = false;

  void Function(SessionInfo info)? onSession;

  /// Gọi mỗi lần vào được agent, kèm bản sao lưu bố cục agent đang giữ cho
  /// máy này (null nếu chưa có).
  void Function(Map<String, dynamic>? backup, int pcRev)? onAuthed;

  /// Khung hình màn hình máy tính mới nhất. Tách khỏi notifyListeners để
  /// mỗi khung hình chỉ vẽ lại ảnh, không dựng lại cả app.
  final screen = ValueNotifier<ScreenFrame?>(null);

  /// Con trỏ từ luồng riêng của agent (x, y, loại), 60 lần/giây khi nó di
  /// chuyển — mới hơn con trỏ trong khung hình. Null khi chưa có.
  final cursor = ValueNotifier<(int, int, int)?>(null);

  /// Chưa có ảnh nền để ghép mảnh: xin agent gửi cả ảnh.
  bool _needFullFrame = true;

  /// Giải mã và ghép khung hình lần lượt, đúng thứ tự nhận.
  Future<void> _frameChain = Future.value();

  /// Agent từ bản này mới gửi được màn hình và nhận trạm bật máy.
  static const screenAgentVersion = 7;

  /// Agent từ bản này mới có chế độ màn hình phụ (chọn màn hình/cửa sổ).
  static const secondScreenAgentVersion = 8;

  /// Agent từ bản này mới cắm được màn hình mở rộng thật (Parsec VDD).
  static const vddAgentVersion = 9;

  /// Nguồn màn hình phụ đang xem không còn (cửa sổ đã đóng, màn hình ảo đã
  /// gỡ): câu báo của agent. Màn hình phụ nghe để mời chọn lại.
  final screenLost = ValueNotifier<String?>(null);

  /// Điện thoại này đang làm trạm bật máy: báo agent địa chỉ của trạm mỗi
  /// lần kết nối. Null nếu không làm trạm.
  Map<String, dynamic>? _relayAnnounce;

  /// Số lần thử liên tiếp không thành. Đủ nhiều thì đi dò lại địa chỉ.
  int _misses = 0;

  /// Thời điểm sẽ thử lại, để giao diện đếm ngược cho người dùng thấy.
  DateTime? retryAt;

  int get retryInSeconds {
    final at = retryAt;
    if (at == null) return 0;
    final left = at.difference(DateTime.now()).inSeconds;
    return left < 0 ? 0 : left;
  }

  bool _stopped = true;
  int _backoff = 1;
  Completer<PairResult>? _pairing;
  Completer<List<RunningProgram>>? _runningReq;
  Completer<ScreenSources>? _sourcesReq;
  Completer<VddReply>? _vddReq;
  Completer<String>? _adoptReq;

  bool get isOnline => state == ConnState.online;

  AppStatus statusOf(String? appId) => appId == null
      ? const AppStatus()
      : (statuses[appId] ?? const AppStatus());

  bool isPending(String? appId) => appId != null && _pending.containsKey(appId);

  void _markPending(String appId) {
    _pending[appId]?.cancel();
    _pending[appId] = Timer(pendingTimeout, () {
      _pending.remove(appId);
      notifyListeners();
    });
    notifyListeners();
  }

  void _clearPending(String appId) {
    final timer = _pending.remove(appId);
    timer?.cancel();
  }

  // ---------------------------------------------------------------- ghép cặp

  /// Mở kết nối tạm, đổi mã 6 số lấy token dài hạn.
  Future<PairResult> pair({
    required String host,
    required int port,
    required String code,
    required String deviceId,
    required String deviceName,
  }) async {
    // Ghép cặp là đường thoát duy nhất khỏi needsPairing, nên dọn trạng thái
    // ngay từ đầu.
    _stopped = false;
    if (state == ConnState.needsPairing) _setState(ConnState.connecting);

    // Khoá phải sẵn sàng TRƯỚC khi mở kết nối. Trước đây nếu vì lý do nào đó
    // khoá chưa có, app vẫn gửi đi chuỗi rỗng và agent trả về "Thiếu khoá
    // công khai" — thông báo đúng nhưng không chỉ ra nguyên nhân ở đâu.
    await identity.ensureReady();

    await _teardown();
    _pairing = Completer<PairResult>();
    try {
      final ch = await _open(host, port);
      _bind(ch);
      _send({
        't': 'pair',
        'code': code,
        'device_id': deviceId,
        'device_name': deviceName,
        // Chỉ khoá công khai được gửi đi. Khoá bí mật ở lại trong máy.
        'pubkey': identity.publicKeyBase64,
      });
      final result =
          await _pairing!.future.timeout(const Duration(seconds: 12));
      _host = host;
      _port = port;
      _deviceId = result.deviceId;
      _stopped = false;
      _backoff = 1;
      _misses = 0;
      retryAt = null;
      lastError = null;
      viaRemote = false;
      _setState(ConnState.online);
      _startPing();
      requestCatalog();
      _announceRelay();
      return result;
    } finally {
      _pairing = null;
    }
  }

  // ----------------------------------------------------------- kết nối thường

  Future<void> start({
    required String host,
    required int port,
    required String deviceId,
  }) async {
    // Đã biết agent không nhận ra thiết bị này thì thử lại chỉ tốn công và
    // làm agent đếm thêm một lần thất bại. Chờ người dùng ghép cặp lại.
    if (state == ConnState.needsPairing) return;

    _host = host;
    _port = port;
    _deviceId = deviceId;
    _stopped = false;
    _backoff = 1;
    _misses = 0;
    lastError = null;
    unawaited(_loadCachedCatalog());

    // Thử địa chỉ đã lưu trước — gần như luôn đúng và nhanh hơn dò tìm.
    await _connectOnce();
    if (isOnline || _stopped || _isTunnelled) return;

    // Không được thì dò ngay lập tức thay vì đợi ba lần hụt. Thiết bị đổi IP là
    // chuyện thường, không việc gì bắt người dùng chờ cả phút.
    _retry?.cancel();
    await _rediscoverThenConnect();
  }

  /// Đổi sang máy tính khác: bỏ mọi thứ của máy cũ (danh sách app, trạng
  /// thái, OBS...). Gọi sau [stop].
  void resetForNewPc() {
    catalog = [];
    catalogById = {};
    statuses = {};
    hostName = '';
    agentVersion = 0;
    remoteHost = '';
    perf = null;
    perfHistory.clear();
    _icons.clear();
    _lastStatus = null;
    wol = null;
    system.value = null;
    obs.value = null;
    pluginStates.value = const {};
    nowPlaying.value = null;
    lastError = null;
    state = ConnState.offline;
    notifyListeners();
  }

  Future<void> stop() async {
    _stopped = true;
    _retry?.cancel();
    await _teardown();
    _setState(ConnState.offline);
  }

  Future<void> _connectOnce() async {
    if (_stopped) return;
    _setState(ConnState.connecting);
    // Đường trong mạng nhà, rồi đường Tailscale nếu máy tính có. Ở ngoài thì
    // đường thứ nhất hỏng (hết giờ) và đường thứ hai vào được.
    var routes = [
      (_host, false),
      if (remoteHost.isNotEmpty && remoteHost != _host) (remoteHost, true),
    ];
    if (_preferRemote) routes = routes.reversed.toList();
    Object? error;
    for (final (host, remote) in routes) {
      if (_stopped) return;
      try {
        final ch = await _open(host, _port);
        viaRemote = remote || _isTailscaleHost(host);
        _preferRemote = remote;
        _bind(ch);
        await _sendAuth();
        _startPing();
        return;
      } catch (e) {
        error = e;
      }
    }
    lastError = _friendly(error ?? 'Network');
    _setState(ConnState.failed);
    _scheduleRetry();
  }

  Future<WebSocketChannel> _open(String host, int port) =>
      openDeckSocket(Uri.parse('ws://$host:$port'));

  void _bind(WebSocketChannel ch) {
    _ch = ch;
    _sub = ch.stream.listen(
      _onMessage,
      onDone: _onClosed,
      onError: (e) {
        lastError = _friendly(e);
        _onClosed();
      },
      cancelOnError: true,
    );
  }

  Future<void> _sendAuth() async {
    await identity.ensureReady();
    final ts = (DateTime.now().millisecondsSinceEpoch / 1000).round();
    final nonce = _randomHex(12);
    final signature = await identity.sign('$_deviceId|$ts|$nonce');
    _send({
      't': 'auth',
      'device_id': _deviceId,
      'ts': ts,
      'nonce': nonce,
      'sig': signature,
      // Gửi kèm để agent đối chiếu: khoá lệch thì nó nói thẳng là cần ghép
      // cặp lại, thay vì báo chữ ký sai rồi cả hai bên cùng đoán.
      'pubkey': identity.publicKeyBase64,
    });
  }

  // ------------------------------------------------------------------- lệnh

  void _send(Map<String, dynamic> msg) {
    final ch = _ch;
    if (ch == null) return;
    ch.sink.add(jsonEncode(msg));
  }

  void requestCatalog() => _send({'t': 'catalog', 'keys': true});

  // ------------------------------------------------------- icon ứng dụng

  void _setCatalog(List<RemoteApp> apps) {
    catalog = [
      for (final a in apps)
        if (a.icon == null && _icons[a.iconKey] != null)
          a.withIcon(_icons[a.iconKey]!)
        else
          a
    ];
    catalogById = {for (final a in catalog) a.id: a};
    notifyListeners();
  }

  /// Mở app là thấy ngay tên và icon lần trước, chưa cần nối được máy tính.
  Future<void> _loadCachedCatalog() async {
    final device = _deviceId;
    if (catalog.isNotEmpty || device.isEmpty) return;
    final raw = await readBlob('catalog', device);
    if (raw == null) return;
    try {
      final apps = [
        for (final e in jsonDecode(utf8.decode(raw)) as List)
          RemoteApp.fromJson((e as Map).cast<String, dynamic>())
      ];
      await _readIcons(apps);
      // Trong lúc đọc, máy tính có thể đã gửi danh sách thật.
      if (catalog.isEmpty && device == _deviceId) _setCatalog(apps);
    } catch (_) {}
  }

  /// Đọc từ máy những icon đã tải lần trước.
  Future<void> _readIcons(List<RemoteApp> apps) async {
    final need = {
      for (final a in apps)
        if (a.iconKey.isNotEmpty && !_icons.containsKey(a.iconKey)) a.iconKey
    };
    await Future.wait([
      for (final key in need)
        readBlob('icons', key).then((b) {
          if (b != null && b.isNotEmpty) _icons[key] = b;
        })
    ]);
  }

  Future<void> _onCatalog(List<RemoteApp> apps) async {
    // Agent bản cũ gửi kèm icon: cất lại như icon tải theo mã.
    for (final a in apps) {
      final icon = a.icon;
      if (icon != null && !_icons.containsKey(a.iconKey)) {
        _icons[a.iconKey] = icon;
        unawaited(writeBlob('icons', a.iconKey, icon));
      }
    }
    _setCatalog(apps);
    unawaited(writeBlob('catalog', _deviceId,
        utf8.encode(jsonEncode([for (final a in apps) a.toCache()]))));

    final keys = {
      for (final a in apps)
        if (a.iconKey.isNotEmpty) a.iconKey
    };
    if (keys.any((k) => !_icons.containsKey(k))) {
      await _readIcons(apps);
      _setCatalog(catalog);
      final missing = keys.where((k) => !_icons.containsKey(k)).toList();
      if (missing.isNotEmpty) _send({'t': 'icons', 'keys': missing});
    }
    _icons.removeWhere((k, _) => !keys.contains(k));
    unawaited(pruneBlobs('icons', keys, 600));
  }

  /// Gói icon: "HDI1" rồi lần lượt [mã 16 ký tự][độ dài 4 byte][PNG].
  void _onIconPacket(Uint8List bytes) {
    final d = ByteData.sublistView(bytes);
    var i = 4;
    var changed = false;
    while (i + 20 <= bytes.length) {
      final key = String.fromCharCodes(bytes, i, i + 16);
      final size = d.getUint32(i + 16);
      i += 20;
      if (i + size > bytes.length) break;
      if (size > 0) {
        final png =
            Uint8List.fromList(Uint8List.sublistView(bytes, i, i + size));
        _icons[key] = png;
        unawaited(writeBlob('icons', key, png));
        changed = true;
      }
      i += size;
    }
    if (changed) _setCatalog(catalog);
  }

  // -------------------------------------------------------- ảnh tự chọn

  Future<Uint8List?> _fetchImage(String key) {
    if (!isOnline || !hasIconKeys) return Future.value();
    final req = _blobReqs[key] ??= Completer<Uint8List?>();
    _send({'t': 'blob_get', 'key': key});
    return req.future.timeout(const Duration(seconds: 20), onTimeout: () {
      _blobReqs.remove(key);
      return null;
    });
  }

  /// Gửi lên máy tính những ảnh bố cục đang dùng mà bên đó chưa có.
  void syncImages(Set<String> keys) {
    if (!isOnline || !hasIconKeys || keys.isEmpty) return;
    _send({'t': 'blob_have', 'keys': keys.toList()});
  }

  Future<void> _sendImages(List<String> keys) async {
    for (final key in keys) {
      final bytes = images.peek(key) ?? await readBlob('images', key);
      if (bytes == null || !isOnline) continue;
      _send({'t': 'blob_put', 'key': key, 'data': base64Encode(bytes)});
    }
  }

  /// Xin một khung hình màn hình. Gọi lại sau khi nhận được khung trước.
  /// [zoom] 1..4: agent cắt vùng quanh con trỏ, gửi ở độ phân giải gốc.
  /// [source] của chế độ màn hình phụ: {'monitor': i} hoặc {'window': hwnd};
  /// bỏ trống là màn hình chính.
  ///
  /// Xin kèm: chỉ gửi phần đổi ("tiles"), luồng con trỏ riêng ("cursor"),
  /// và cả ảnh ("full") khi chưa có ảnh nền. Agent cũ bỏ qua các trường này.
  void requestScreen(String level,
          {double zoom = 1, Map<String, int>? source}) =>
      _send({
        't': 'screen',
        'level': level,
        'zoom': zoom,
        if (source != null) 'source': source,
        'tiles': true,
        'cursor': true,
        if (_needFullFrame || screen.value?.image == null) 'full': true,
      });

  /// Các màn hình và cửa sổ trên máy tính, để chọn làm màn hình phụ.
  Future<ScreenSources> listSources() {
    _sourcesReq?.completeError(StateError(t('Đã thay bằng yêu cầu mới')));
    final req = _sourcesReq = Completer<ScreenSources>();
    _send({'t': 'sources'});
    return req.future.timeout(const Duration(seconds: 15),
        onTimeout: () => throw StateError(t('Thiết bị không trả lời')));
  }

  /// Xin agent cắm một màn hình mở rộng thật vào Windows, độ phân giải hợp
  /// với điện thoại ([w]×[h] điểm ảnh thật). Có thể mất vài giây.
  Future<VddReply> vddOn(int w, int h) =>
      _vddAsk({'t': 'vdd', 'on': true, 'w': w, 'h': h});

  /// Thôi dùng màn hình mở rộng: agent rút ra sau vài giây.
  void vddOff() => _send({'t': 'vdd', 'on': false});

  /// Mở bộ cài driver trên máy tính (Windows hỏi quyền Administrator).
  Future<VddReply> vddInstall() => _vddAsk({'t': 'vdd_install'});

  Future<VddReply> _vddAsk(Map<String, dynamic> msg) {
    _vddReq?.completeError(StateError(t('Đã thay bằng yêu cầu mới')));
    final req = _vddReq = Completer<VddReply>();
    _send(msg);
    return req.future.timeout(const Duration(seconds: 25),
        onTimeout: () => throw StateError(t('Thiết bị không trả lời')));
  }

  /// Chạm trên màn hình phụ. [x], [y] là vị trí theo tỉ lệ 0..1 trong nguồn.
  /// [action]: move, down, up, click, double, right, scroll.
  void pointer(Map<String, int> source, double x, double y, String action,
          {int dy = 0, int dx = 0}) =>
      _send({
        't': 'pointer',
        'source': source,
        'x': x,
        'y': y,
        'action': action,
        if (dy != 0) 'dy': dy,
        if (dx != 0) 'dx': dx,
      });

  void stopScreen() {
    _send({'t': 'screen', 'off': true});
    resetScreen();
  }

  /// Bỏ ảnh đang có (đổi nguồn xem): lần xin sau agent gửi lại cả ảnh.
  void resetScreen() {
    screen.value = null;
    cursor.value = null;
    _needFullFrame = true;
  }

  /// Bật/tắt vai trò trạm bật máy của điện thoại này. [ip] là địa chỉ
  /// Tailscale của điện thoại; null để thôi làm trạm.
  void setRelay({String? ip, int port = 8788}) {
    _relayAnnounce = ip == null || ip.isEmpty
        ? {'t': 'relay', 'on': false}
        : {'t': 'relay', 'on': true, 'ip': ip, 'port': port};
    _announceRelay();
  }

  void _announceRelay() {
    final msg = _relayAnnounce;
    if (msg != null && isOnline) _send(msg);
  }

  void _readBackup(Map<String, dynamic> msg) {
    final b = msg['backup'];
    onAuthed?.call(b is Map ? b.cast<String, dynamic>() : null,
        (msg['pc_rev'] as num?)?.toInt() ?? 0);
  }

  /// Gửi bản sao lưu bố cục lên agent.
  void sendBackup(Map<String, dynamic> data) =>
      _send({'t': 'backup', 'data': data});

  void _readSession(Map<String, dynamic> msg) {
    if (!msg.containsKey('wake_key')) return; // agent cũ
    final info = SessionInfo.fromJson(msg);
    if (info.remoteHost.isNotEmpty) remoteHost = info.remoteHost;
    onSession?.call(info);
  }

  /// Agent báo đang quét thì cứ vài giây hỏi lại một lần. Nếu gói tin thông
  /// báo hoàn tất bị lạc vì lý do nào đó, app vẫn tự thoát khỏi cảnh chờ.
  void _startCatalogPoll() {
    _catalogPoll?.cancel();
    _catalogPoll = Timer.periodic(const Duration(seconds: 3), (t) {
      if (!isOnline || !catalogLoading) {
        t.cancel();
        _catalogPoll = null;
        return;
      }
      requestCatalog();
    });
  }

  void rescan() => _send({'t': 'rescan'});

  void launch(String appId, {bool toggle = true}) {
    // Chỉ đánh dấu chờ khi app thật sự chưa chạy; bấm vào app đang chạy là
    // thu nhỏ chứ không phải mở, không nên đổi viền sang tím.
    if (!statusOf(appId).running) _markPending(appId);
    _send({'t': 'launch', 'app_id': appId, 'toggle': toggle});
  }

  void close(String appId) {
    _clearPending(appId);
    _send({'t': 'close', 'app_id': appId});
    notifyListeners();
  }

  void macro(List<String> keys) => _send({'t': 'macro', 'keys': keys});

  /// Chọn đúng một cửa sổ, như bấm ô xem trước trên taskbar. Cửa sổ đang ở
  /// trước thì agent thu nhỏ nó.
  void focusWindow(String appId, int hwnd) =>
      _send({'t': 'focus_window', 'app_id': appId, 'hwnd': hwnd});

  /// Đóng một cửa sổ. Bỏ nó khỏi danh sách ngay để số trên ô cập nhật tức
  /// thì; agent gửi trạng thái thật ngay sau đó để sửa nếu đoán sai.
  void closeWindow(String appId, int hwnd) {
    _send({'t': 'close_window', 'app_id': appId, 'hwnd': hwnd});
    final old = statuses[appId];
    if (old == null) return;
    _lastStatus = null; // vừa đoán trước: gói sau dù giống cũ vẫn phải đọc
    final left = old.wins.where((w) => w.hwnd != hwnd).toList();
    statuses[appId] = AppStatus(
      running: old.running,
      windows: old.windows > 1 ? old.windows - 1 : old.windows,
      volume: old.volume,
      muted: old.muted,
      wins: left.length >= 2 ? left : const [],
    );
    notifyListeners();
  }

  // ------------------------------------------------- touchpad, bàn phím ảo

  void mouseMove(int dx, int dy) =>
      _send({'t': 'mouse_move', 'dx': dx, 'dy': dy});

  /// button: left | right | middle. action: click | double | down | up.
  void mouseButton(String button, [String action = 'click']) =>
      _send({'t': 'mouse_button', 'button': button, 'action': action});

  /// Số nấc cuộn. dy dương là cuộn lên.
  void mouseScroll({int dy = 0, int dx = 0}) =>
      _send({'t': 'mouse_scroll', 'dy': dy, 'dx': dx});

  void typeText(String text) => _send({'t': 'type_text', 'text': text});

  /// Bật/tắt đo hiệu năng. Agent chỉ đo khi có người xem, nên rời tab là
  /// phải tắt. Nhớ lại để kết nối lại giữa chừng thì tự xin tiếp.
  /// Màn hình chờ mở: xin agent gửi bài đang phát mỗi khi đổi.
  void nowPlayingWatch(bool on, {String who = 'standby'}) {
    _nowPlayingWanted = watch('now_playing_watch', who, on);
    if (!_nowPlayingWanted) nowPlaying.value = null;
  }

  void perfWatch(bool on, {String who = 'perf'}) {
    _perfWanted = watch('perf_watch', who, on);
    if (!_perfWanted) perf = null;
  }

  /// Bật/tắt một luồng theo dõi cho [who]. Chỉ báo agent khi cả nhóm đổi
  /// từ không ai cần sang có người cần hoặc ngược lại. Trả về còn ai cần.
  bool watch(String command, String who, bool on) {
    final set = _watchers.putIfAbsent(command, () => <String>{});
    final before = set.isNotEmpty;
    on ? set.add(who) : set.remove(who);
    final after = set.isNotEmpty;
    if (before != after) _send({'t': command, 'on': after});
    if (!after) {
      if (command == 'system_watch') system.value = null;
      if (command == 'obs_watch') obs.value = null;
    }
    return after;
  }

  bool watching(String command) => _watchers[command]?.isNotEmpty ?? false;

  // ------------------------------------------------------------ ô mới

  void openUrl(String url) => _send({'t': 'open_url', 'url': url});

  void typeSnippet(String text, {bool enter = false}) =>
      _send({'t': 'text', 'text': text, 'enter': enter});

  void systemAction(String action, [Map<String, dynamic>? params]) =>
      _send({'t': 'system', 'action': action, 'params': params ?? const {}});

  void obsAction(String action, Map<String, dynamic> params) =>
      _send({'t': 'obs', 'action': action, 'params': params});

  void obsConfig(String host, int port, String password) => _send(
      {'t': 'obs_config', 'host': host, 'port': port, 'password': password});

  void pluginRun(String plugin, String action, [Map<String, dynamic>? args]) =>
      _send({
        't': 'plugin_run',
        'plugin': plugin,
        'action': action,
        'args': args ?? const {}
      });

  /// Hỏi trạng thái các lệnh plugin đang có ô (trả lời cập nhật
  /// [pluginStates]).
  void pluginStateQuery(List<(String, String)> items) {
    if (items.isEmpty) return;
    _send({
      't': 'plugin_state',
      'items': [
        for (final (p, a) in items) {'plugin': p, 'action': a}
      ],
    });
  }

  Future<Map<String, dynamic>> _ask(
      String reply, Map<String, dynamic> msg, Duration timeout) {
    _asks.remove(reply)?.completeError(StateError(t('Đã thay bằng yêu cầu mới')));
    final req = _asks[reply] = Completer<Map<String, dynamic>>();
    _send(msg);
    return req.future.timeout(timeout, onTimeout: () {
      _asks.remove(reply);
      throw StateError(t('Thiết bị không trả lời'));
    });
  }

  /// Danh sách lệnh plugin trên máy tính.
  Future<List<PluginAction>> plugins() async {
    final r = await _ask('plugins', {'t': 'plugins'}, const Duration(seconds: 10));
    return [
      for (final p in (r['plugins'] as List? ?? const []))
        for (final a in ((p as Map)['actions'] as List? ?? const []))
          PluginAction('${p['id']}', '${p['name'] ?? p['id']}',
              '${(a as Map)['id']}', '${a['label'] ?? a['id']}',
              '${a['icon'] ?? ''}', a['has_state'] == true),
    ];
  }

  /// Ghi phím gõ trên bàn phím máy tính thành các bước macro (Esc để dừng).
  Future<List<String>> recordMacro({int seconds = 15}) async {
    final r = await _ask('macro_recorded',
        {'t': 'macro_record', 'seconds': seconds},
        Duration(seconds: seconds + 10));
    return (r['steps'] as List? ?? const []).map((e) => '$e').toList();
  }

  void layoutSave(String name, Map<String, dynamic> data) =>
      _send({'t': 'layout_save', 'name': name, 'data': data});

  Future<List<LayoutFile>> layoutList() async {
    final r = await _ask(
        'layout_list', {'t': 'layout_list'}, const Duration(seconds: 10));
    return [
      for (final f in (r['files'] as List? ?? const []))
        LayoutFile('${f['name']}', '${f['file']}',
            (f['time'] as num?)?.toInt() ?? 0),
    ];
  }

  Future<Map<String, dynamic>> layoutLoad(String file) async {
    final r = await _ask('layout_file', {'t': 'layout_load', 'file': file},
        const Duration(seconds: 10));
    return (r['data'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  /// Một phím hoặc tổ hợp: 'enter', 'backspace', 'ctrl+c'...
  void key(String combo) => _send({'t': 'key', 'combo': combo});

  /// Ô chế độ: mở/đóng nhiều app theo thứ tự.
  void scene(List<SceneStep> steps) =>
      _send({'t': 'scene', 'steps': steps.map((s) => s.toJson()).toList()});

  /// Danh sách chương trình đang có cửa sổ trên thiết bị.
  Future<List<RunningProgram>> listRunning() {
    _runningReq?.completeError(StateError(t('Đã thay bằng yêu cầu mới')));
    final req = _runningReq = Completer<List<RunningProgram>>();
    _send({'t': 'running'});
    return req.future.timeout(const Duration(seconds: 20),
        onTimeout: () => throw StateError(t('Thiết bị không trả lời')));
  }

  /// Thêm một chương trình đang mở vào danh sách ứng dụng. Trả về app_id.
  Future<String> adopt(String token) {
    _adoptReq?.completeError(StateError(t('Đã thay bằng yêu cầu mới')));
    final req = _adoptReq = Completer<String>();
    _send({'t': 'adopt', 'token': token});
    return req.future.timeout(const Duration(seconds: 15),
        onTimeout: () => throw StateError(t('Thiết bị không trả lời')));
  }

  /// lock | sleep | restart | shutdown. `force` đóng luôn app chưa lưu thay
  /// vì để Windows dừng lại hỏi — mà lúc đó không ai ngồi trước máy để bấm.
  void power(String action, {bool force = false}) =>
      _send({'t': 'power', 'action': action, 'force': force});

  void media(String action) => _send({'t': 'media', 'action': action});

  void appVolume(String appId, String action) =>
      _send({'t': 'app_volume', 'app_id': appId, 'action': action});

  /// Báo cho agent biết những app nào đang có ô âm lượng, để nó chỉ đo mức
  /// âm lượng của bấy nhiêu app thay vì tất cả.
  void watchVolume(Iterable<String> appIds) =>
      _send({'t': 'watch_volume', 'app_ids': appIds.toList()});

  // ---------------------------------------------------------- khung hình

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// Dựng ảnh cho gói vừa nhận: cả ảnh, giữ ảnh cũ, hoặc ghép các mảnh đổi
  /// lên ảnh cũ.
  Future<void> _applyFrame(ScreenPacket pkt) async {
    final old = screen.value?.image;
    final jpeg = pkt.jpeg;
    final tiles = pkt.tiles;
    if (jpeg != null && jpeg.isNotEmpty) {
      final img = await _decode(jpeg);
      _needFullFrame = false;
      screen.value = pkt.meta.withImage(img);
      return;
    }
    if (tiles == null) {
      // Không đổi: giữ ảnh cũ, chỉ cập nhật con trỏ.
      if (old == null) _needFullFrame = true;
      screen.value = pkt.meta.withImage(old);
      return;
    }
    if (old == null || old.width != pkt.imageW || old.height != pkt.imageH) {
      // Không có ảnh nền khớp cỡ (vừa đổi nguồn): xin lại cả ảnh.
      _needFullFrame = true;
      screen.value = pkt.meta.withImage(old);
      return;
    }
    final parts = [for (final t in tiles) (t, await _decode(t.jpeg))];
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.none;
    canvas.drawImage(old, ui.Offset.zero, paint);
    for (final (t, img) in parts) {
      canvas.drawImage(img, ui.Offset(t.x.toDouble(), t.y.toDouble()), paint);
    }
    final picture = rec.endRecording();
    final img = await picture.toImage(pkt.imageW, pkt.imageH);
    picture.dispose();
    for (final (_, part) in parts) {
      part.dispose();
    }
    screen.value = pkt.meta.withImage(img);
  }

  // -------------------------------------------------------------- nhận tin

  void _onMessage(dynamic raw) {
    // Gói nhị phân duy nhất là khung hình màn hình.
    if (raw is! String) {
      final bytes = raw is ByteBuffer
          ? raw.asUint8List()
          : raw is Uint8List
              ? raw
              : raw is List<int>
                  ? Uint8List.fromList(raw)
                  : null;
      if (bytes == null || bytes.length < 9) return;
      // Luồng con trỏ: 9 byte "HDC1", x, y, loại.
      if (bytes[0] == 0x48 &&
          bytes[1] == 0x44 &&
          bytes[2] == 0x43 &&
          bytes[3] == 0x31) {
        final d = ByteData.sublistView(bytes);
        cursor.value = (d.getInt16(4), d.getInt16(6), bytes[8]);
        return;
      }
      final magic = String.fromCharCodes(bytes, 0, 4);
      if (magic == 'HDI1') {
        _onIconPacket(bytes);
        return;
      }
      if (magic == 'HDB1' && bytes.length >= 36) {
        final data = Uint8List.fromList(Uint8List.sublistView(bytes, 36));
        _blobReqs
            .remove(String.fromCharCodes(bytes, 4, 36))
            ?.complete(data.isEmpty ? null : data);
        return;
      }
      final pkt = ScreenPacket.parse(bytes);
      if (pkt == null) return;
      _frameChain = _frameChain
          .then((_) => _applyFrame(pkt))
          .catchError((Object e) => debugPrint('HeDeck: lỗi khung hình ($e)'));
      return;
    }
    // Máy tính báo lại trạng thái y như cũ: khỏi đọc, khỏi vẽ lại.
    if (raw == _lastStatus) return;
    late final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    switch (msg['t']) {
      case 'paired':
        _pairing?.complete(PairResult(
          msg['device_id'] as String,
          msg['host_name'] as String? ?? '',
          msg['fingerprint'] as String? ?? '',
        ));
        hostName = msg['host_name'] as String? ?? '';
        agentVersion = (msg['v'] as num?)?.toInt() ?? 0;
        _readWol(msg['wol']);
        _readSession(msg);
        _readBackup(msg);
        break;

      case 'session':
        _readSession(msg);
        break;

      case 'auth_ok':
        hostName = msg['host_name'] as String? ?? hostName;
        agentVersion = (msg['v'] as num?)?.toInt() ?? 0;
        if (agentVersion < minAgentVersion) {
          debugPrint('HeDeck: agent v$agentVersion cũ hơn v$minAgentVersion '
              '— cần chạy lại run_agent.bat');
        }
        _readWol(msg['wol']);
        _readSession(msg);
        lastError = null;
        _backoff = 1;
        _misses = 0;
        retryAt = null;
        _setState(ConnState.online);
        requestCatalog();
        // Agent mới kết nối không nhớ gì: xin lại mọi luồng đang cần.
        for (final e in _watchers.entries) {
          if (e.value.isNotEmpty) _send({'t': e.key, 'on': true});
        }
        _announceRelay();
        _readBackup(msg);
        images.retryMissing();
        break;

      case 'catalog_pending':
        catalogLoading = true;
        catalogPolls++;
        _startCatalogPoll();
        notifyListeners();
        break;

      case 'catalog':
        catalogLoading = false;
        catalogPolls = 0;
        _catalogPoll?.cancel();
        _catalogPoll = null;
        unawaited(_onCatalog((msg['apps'] as List)
            .map((e) => RemoteApp.fromJson(e as Map<String, dynamic>))
            .toList()));
        break;

      case 'blob_missing':
        unawaited(_sendImages(
            (msg['keys'] as List? ?? const []).whereType<String>().toList()));
        break;

      case 'volume':
        final id = msg['app_id'] as String?;
        if (id != null) {
          _lastStatus = null;
          final old = statuses[id] ?? const AppStatus();
          statuses[id] = AppStatus(
            running: old.running,
            windows: old.windows,
            volume: (msg['volume'] as num?)?.toDouble() ?? old.volume,
            muted: msg['muted'] as bool? ?? old.muted,
            wins: old.wins,
          );
          notifyListeners();
        }
        break;

      case 'status':
        _lastStatus = raw;
        final apps = (msg['apps'] as Map).cast<String, dynamic>();
        final next = {
          for (final e in apps.entries)
            e.key: AppStatus(
              running: (e.value as Map)['running'] as bool? ?? false,
              windows: (e.value as Map)['windows'] as int? ?? 0,
              volume: ((e.value as Map)['volume'] as num?)?.toDouble() ?? -1,
              muted: (e.value as Map)['muted'] as bool? ?? false,
              wins: ((e.value as Map)['wins'] as List? ?? const [])
                  .map((w) =>
                      RemoteWindow.fromJson((w as Map).cast<String, dynamic>()))
                  .toList(),
            )
        };
        var changed = !mapEquals(next, statuses);
        statuses = next;
        final fg = msg['fg'];
        if (fg is Map) {
          final front = (fg['apps'] as List? ?? const []).cast<String>();
          final desk = fg['desk'] as bool? ?? false;
          changed = changed ||
              desk != foregroundDesktop ||
              !listEquals(front, foregroundApps);
          foregroundApps = front;
          foregroundDesktop = desk;
        }
        // Cửa sổ đã hiện ra thì thôi chờ: viền tím nhường chỗ cho viền xanh.
        for (final id in _pending.keys.toList()) {
          if (statuses[id]?.running == true) {
            _clearPending(id);
            changed = true;
          }
        }
        if (changed) notifyListeners();
        break;

      case 'now_playing':
        nowPlaying.value = NowPlaying.fromJson(msg, nowPlaying.value, _lastArt);
        _lastArt = msg['art'] as String?;
        break;

      case 'system':
        system.value = SystemState.fromJson(msg);
        break;

      case 'obs':
        obs.value = ObsState.fromJson(msg);
        break;

      case 'plugin_state':
        final states = Map<String, PluginState>.of(pluginStates.value);
        for (final it in (msg['items'] as List? ?? const [])) {
          if (it is! Map) continue;
          final key = '${it['plugin']}|${it['action']}';
          final st = PluginState.parse(it['state']);
          st == null ? states.remove(key) : states[key] = st;
        }
        if (!mapEquals(states, pluginStates.value)) pluginStates.value = states;
        break;

      case 'toast':
        toasts.add(t(msg['msg'] as String? ?? ''));
        break;

      case 'layout_push':
        final data = msg['data'];
        if (data is Map) {
          onLayoutPush?.call(data.cast<String, dynamic>(),
              (msg['pc_rev'] as num?)?.toInt() ?? 0);
        }
        break;

      case 'plugins':
      case 'macro_recorded':
      case 'layout_list':
      case 'layout_file':
        _asks.remove(msg['t'])?.complete(msg);
        break;

      case 'perf':
        final sample = PerfSample.fromJson(msg);
        _recordPerf(sample);
        onPerf?.call(sample);
        perf = sample;
        break;

      case 'running':
        final req = _runningReq;
        _runningReq = null;
        req?.complete((msg['apps'] as List? ?? const [])
            .map((e) =>
                RunningProgram.fromJson((e as Map).cast<String, dynamic>()))
            .toList());
        break;

      case 'adopted':
        final req = _adoptReq;
        _adoptReq = null;
        req?.complete(msg['app_id'] as String);
        break;

      case 'sources':
        final req = _sourcesReq;
        _sourcesReq = null;
        List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
            (msg[key] as List? ?? const [])
                .map((e) => f((e as Map).cast<String, dynamic>()))
                .toList();
        req?.complete(ScreenSources(list('monitors', ScreenMonitor.fromJson),
            list('windows', ScreenWindow.fromJson), msg['vdd'] == true));
        break;

      case 'vdd':
        final req = _vddReq;
        _vddReq = null;
        req?.complete(VddReply('${msg['state'] ?? 'error'}',
            monitor: (msg['monitor'] as num?)?.toInt() ?? -1,
            width: (msg['w'] as num?)?.toInt() ?? 0,
            height: (msg['h'] as num?)?.toInt() ?? 0,
            message: t(msg['msg'] as String? ?? '')));
        break;

      case 'screen_lost':
        screenLost.value = t(msg['msg'] as String? ?? 'Nguồn hình không còn');
        break;

      case 'pong':
        final sent = msg['ts'];
        if (sent is int) {
          latency.value = DateTime.now().millisecondsSinceEpoch - sent;
        }
        break;

      case 'error':
        // Máy tính gửi câu tiếng Việt; t() đổi sang tiếng Anh nếu có bản dịch.
        lastError = t(msg['msg'] as String? ?? 'Lỗi không rõ');
        if (_pairing != null && !_pairing!.isCompleted) {
          _pairing!.completeError(StateError(lastError!));
        }
        // Lỗi trả về khi đang chờ danh sách cửa sổ hay đang thêm app thì là
        // lỗi của yêu cầu đó, đừng để màn hình chờ mãi.
        for (final req in [_runningReq, _adoptReq, _sourcesReq, _vddReq]) {
          if (req != null && !req.isCompleted) {
            req.completeError(StateError(lastError!));
          }
        }
        _runningReq = null;
        _adoptReq = null;
        _sourcesReq = null;
        _vddReq = null;
        final hadAsk = _asks.isNotEmpty;
        for (final req in _asks.values) {
          req.completeError(StateError(lastError!));
        }
        _asks.clear();
        // Lỗi của một lệnh bấm từ ô (macro bị tắt, OBS chưa mở...): báo
        // người dùng thay vì im lặng như chưa bấm.
        if (msg['fatal'] != true && !hadAsk) toasts.add(lastError!);
        if (msg['fatal'] == true) {
          final code = msg['code'] as String? ?? '';
          final text = lastError ?? '';
          final unknownDevice = code == 'unknown_device' ||
              code == 'key_changed' ||
              code == 'bad_signature' ||
              (code.isEmpty &&
                  (text.contains('chưa được ghép cặp') ||
                      text.contains('Chữ ký') ||
                      text.contains('Chưa xác thực')));
          if (unknownDevice) {
            // Ghép cặp lại là việc của người dùng, thử lại tự động vô nghĩa.
            _stopped = true;
            _setState(ConnState.needsPairing);
          } else {
            // Bị chặn tạm, quá tải... đều là tình huống sẽ tự hết. Cứ thử lại.
            _setState(ConnState.failed);
          }
        } else {
          notifyListeners();
        }
        break;
    }
  }

  void _recordPerf(PerfSample s) {
    void push(String key, double? v) {
      if (v == null) return;
      final list = perfHistory.putIfAbsent(key, () => []);
      list.add(v);
      if (list.length > perfHistoryLength) list.removeAt(0);
    }

    push('cpuTemp', s.cpuTemp);
    push('gpuTemp', s.gpuTemp);
    push('fps', s.fps);
    push('cpuLoad', s.cpuLoad);
    push('gpuLoad', s.gpuLoad);
    push('ram', s.ramPercent);
  }

  void _readWol(dynamic raw) {
    if (raw is! Map) return;
    wol = WolInfo.fromJson(raw.cast<String, dynamic>());
    onWolInfo?.call(wol!);
  }

  void _onClosed() {
    _ping?.cancel();
    _ch = null;
    for (final req in _asks.values) {
      req.completeError(StateError(t('Mất kết nối tới máy tính')));
    }
    _asks.clear();
    latency.value = null;
    screen.value = null;
    statuses = {};
    _lastStatus = null;
    perfHistory.clear();
    for (final req in _blobReqs.values) {
      req.complete(null);
    }
    _blobReqs.clear();
    for (final timer in _pending.values) {
      timer.cancel();
    }
    _pending.clear();
    _catalogPoll?.cancel();
    _catalogPoll = null;
    catalogLoading = false;
    catalogPolls = 0;

    // Agent gửi lỗi rồi đóng socket ngay, nên hàm này chạy ngay sau khi ta
    // vừa đặt needsPairing. Không được ghi đè: mất trạng thái đó thì app coi
    // như mất kết nối bình thường và lại thử lại vô ích, còn người dùng thì
    // không bao giờ thấy nút "Ghép cặp lại".
    if (state == ConnState.needsPairing) {
      notifyListeners();
      return;
    }

    if (_stopped) {
      _setState(ConnState.offline);
    } else {
      _setState(ConnState.connecting);
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _retry?.cancel();
    final wait = Duration(seconds: _backoff);
    _backoff = min(_backoff * 2, 20);
    _misses++;
    retryAt = DateTime.now().add(wait);
    notifyListeners();
    // Sau vài lần hụt, nhiều khả năng router đã cấp IP khác cho thiết bị.
    // Đi dò lại bằng mDNS thay vì kiên trì gọi vào địa chỉ đã chết.
    _retry =
        Timer(wait, _misses % 3 == 0 ? _rediscoverThenConnect : _connectOnce);
  }

  /// Địa chỉ vòng lặp nội bộ nghĩa là đang đi qua đường hầm `adb reverse`
  /// (máy ảo hoặc cáp USB). Địa chỉ LAN dò được sẽ không tới nơi, nên tuyệt
  /// đối không ghi đè.
  bool get _isTunnelled =>
      _host == '127.0.0.1' || _host == 'localhost' || _host.startsWith('127.');

  Future<void> _rediscoverThenConnect() async {
    if (_stopped) return;
    if (_isTunnelled) {
      await _connectOnce();
      return;
    }
    try {
      final hosts = await discoverHosts(timeout: const Duration(seconds: 3));
      if (hosts.isNotEmpty) {
        final found = hosts.first;
        if (found.ip != _host || found.port != _port) {
          _host = found.ip;
          _port = found.port;
          onHostChanged?.call(_host, _port);
          _backoff = 1;
        }
      }
    } catch (_) {
      // Dò không ra cũng không sao, cứ thử địa chỉ cũ.
    }
    await _connectOnce();
  }

  /// Thử lại ngay, bỏ qua thời gian chờ. Dùng cho nút bấm tay và lúc app
  /// quay lại tiền cảnh.
  Future<void> reconnectNow() async {
    if (state == ConnState.needsPairing || isOnline) return;
    _retry?.cancel();
    _backoff = 1;
    _misses = 0;
    _stopped = false;
    await _connectOnce();
  }

  void _startPing() {
    _ping?.cancel();
    _ping = Timer.periodic(const Duration(seconds: 5), (_) {
      _send({'t': 'ping', 'ts': DateTime.now().millisecondsSinceEpoch});
    });
  }

  Future<void> _teardown() async {
    _ping?.cancel();
    _catalogPoll?.cancel();
    _catalogPoll = null;
    await _sub?.cancel();
    _sub = null;
    await _ch?.sink.close();
    _ch = null;
  }

  void _setState(ConnState s) {
    state = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _stopped = true;
    _retry?.cancel();
    _teardown();
    super.dispose();
  }

  // ---------------------------------------------------------------- tiện ích

  static String _friendly(Object e) {
    final s = e.toString();
    if (s.contains('khoá điện thoại') || s.contains('phone key')) {
      // Giữ nguyên câu chữ từ DeviceIdentity, nó đã nói rõ nguyên nhân —
      // ở ngôn ngữ nào cũng vậy, nên so cả hai.
      return s.replaceFirst(RegExp(r'^\w+Error: '), '');
    }
    if (s.contains('refused')) {
      return t('Máy tính từ chối kết nối — HeDeck trên máy tính đã mở chưa?');
    }
    if (s.contains('mạng nội bộ')) {
      return t('Máy tính chỉ nhận kết nối từ mạng nhà hoặc Tailscale');
    }
    if (s.contains('timed out') || s.contains('timeout')) {
      return t('Hết thời gian chờ — kiểm tra Wi-Fi và tường lửa');
    }
    if (s.contains('unreachable') || s.contains('Network')) {
      return t('Không tới được máy — hai thiết bị có cùng Wi-Fi không?');
    }
    return t('Không kết nối được');
  }

  /// Địa chỉ Tailscale (100.64.0.0/10): bản web mở bằng địa chỉ này là đang
  /// đi đường Tailscale, ở nhà hay ở ngoài đều vậy.
  static bool _isTailscaleHost(String host) {
    final p = host.split('.');
    if (p.length != 4) return false;
    final a = int.tryParse(p[0]), b = int.tryParse(p[1]);
    return a == 100 && b != null && (b & 0xC0) == 64;
  }

  static String _randomHex(int bytes) {
    final rnd = Random.secure();
    return List.generate(bytes, (_) => rnd.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}
