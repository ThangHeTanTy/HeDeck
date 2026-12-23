import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../services/deck_connection.dart';
import '../services/live_tiles.dart';
import '../services/platform/blob_store_io.dart'
    if (dart.library.js_interop) '../services/platform/blob_store_web.dart';
import '../theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/custom_image.dart';
import '../widgets/icon_library.dart';

/// Trả về DeckTile mới, hoặc DeckTile.empty nếu người dùng xoá ô.
class TileEditScreen extends StatefulWidget {
  final DeckTile tile;

  /// Ô trong thư mục không được là thư mục (không lồng nhau).
  final bool allowFolder;
  const TileEditScreen(
      {super.key, required this.tile, this.allowFolder = true});

  @override
  State<TileEditScreen> createState() => _TileEditScreenState();
}

class _TileEditScreenState extends State<TileEditScreen> {
  late TileKind _kind;
  String? _appId;
  String _volumeAction = 'up';
  bool _isToggle = false;

  /// Các bước của ô chế độ.
  late List<SceneStep> _steps;

  /// Mặt đang sửa: 0 là mặt chính, 1 là mặt phụ.
  int _editingFace = 0;

  late List<TextEditingController> _label;
  late List<TextEditingController> _macro;
  late List<String> _icon;
  late List<int> _accent;
  late List<String> _media;

  String _search = '';

  /// Thông số của các loại ô mới (xem DeckTile.params).
  late Map<String, dynamic> _params;
  late int _span;
  late final TextEditingController _url, _text, _minutes;
  late final TextEditingController _obsScene, _obsSource;
  Future<List<PluginAction>>? _plugins;
  bool _recording = false;
  late final DeckConnection _conn;
  late final String _who = 'editor${identityHashCode(this)}';

  // Getter chứ không phải hằng: tên phải theo ngôn ngữ đang chọn.
  static Map<String, (String, String)> get _macroPresets => {
    t('Chuyển cửa sổ'): ('alt+tab', 'swap'),
    t('Hiện desktop'): ('win+d', 'desktop'),
    t('Khoá máy'): ('win+l', 'lock'),
    t('Chụp màn hình'): ('win+shift+s', 'image'),
    t('Bảng lệnh VS Code'): ('ctrl+shift+p', 'code'),
    t('Đóng cửa sổ'): ('alt+f4', 'close'),
    t('Lưu'): ('ctrl+s', 'save'),
    t('Hoàn tác'): ('ctrl+z', 'undo'),
  };

  @override
  void initState() {
    super.initState();
    final t = widget.tile;
    _kind = t.kind == TileKind.empty ? TileKind.app : t.kind;
    _appId = t.appId;
    _volumeAction = t.volumeAction ?? 'up';
    _isToggle = t.isToggle;
    _steps = List.of(t.steps);

    _label = [
      TextEditingController(text: t.front.label),
      TextEditingController(text: t.back.label),
    ];
    _macro = [
      TextEditingController(text: t.front.keys.join(', ')),
      TextEditingController(text: t.back.keys.join(', ')),
    ];
    _icon = [t.front.icon, t.back.icon];
    _accent = [t.front.accent, t.back.accent];
    _media = [t.front.mediaAction ?? 'playpause', t.back.mediaAction ?? 'mute'];
    _macro[0].text = t.front.keys.join('\n');
    _macro[1].text = t.back.keys.join('\n');

    _params = Map<String, dynamic>.of(t.params);
    _span = t.span;
    _url = TextEditingController(text: t.param('url'));
    _text = TextEditingController(text: t.param('text'));
    _minutes = TextEditingController(
        text: '${(t.intParam('seconds', 1500) / 60).round()}');
    _obsScene = TextEditingController(text: t.param('scene'));
    _obsSource = TextEditingController(
        text: t.param('action') == 'mute' ? t.param('input') : t.param('source'));

    // Trình sửa cần danh sách loa, cảnh OBS... nên xin agent gửi trạng thái
    // trong lúc mở.
    _conn = context.read<DeckConnection>();
    if (_conn.isOnline && _conn.hasNewTiles) {
      _conn.watch('system_watch', _who, true);
      _conn.watch('obs_watch', _who, true);
    }
    if (_kind == TileKind.plugin) _loadPlugins();
  }

  @override
  void dispose() {
    for (final c in [..._label, ..._macro, _url, _text, _minutes, _obsScene,
        _obsSource]) {
      c.dispose();
    }
    _conn.watch('system_watch', _who, false);
    _conn.watch('obs_watch', _who, false);
    super.dispose();
  }

  void _loadPlugins() {
    if (_plugins != null || !_conn.isOnline || !_conn.hasNewTiles) return;
    _plugins = _conn.plugins();
  }

  /// Mỗi dòng một bước. Dòng phím thường vẫn cho ngăn bằng dấu phẩy như bản
  /// cũ; dòng "text:" giữ nguyên dấu phẩy trong câu.
  List<String> _keysOf(int face) => [
        for (final line in _macro[face].text.split('\n'))
          if (line.trim().toLowerCase().startsWith('text:'))
            line.trim()
          else
            ...line.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty),
      ];

  TileFace _buildFace(int i) => TileFace(
        label: _label[i].text.trim(),
        icon: _icon[i],
        accent: _accent[i],
        keys: _kind == TileKind.macro ? _keysOf(i) : const [],
        mediaAction: _kind == TileKind.media ? _media[i] : null,
      );

  /// Thông số cần lưu cho loại ô đang chọn; null nếu còn thiếu (đã báo).
  Map<String, dynamic>? _buildParams() {
    switch (_kind) {
      case TileKind.url:
        final url = _url.text.trim();
        if (url.isEmpty || url.contains(' ')) {
          _toast(t('Nhập địa chỉ web, ví dụ youtube.com'));
          return null;
        }
        return {'url': url};
      case TileKind.text:
        if (_text.text.isEmpty) {
          _toast(t('Nhập đoạn văn cần gõ'));
          return null;
        }
        return {'text': _text.text, if (_params['enter'] == true) 'enter': true};
      case TileKind.system:
        final action = '${_params['action'] ?? 'mic'}';
        final devices = _params['devices'];
        return {
          'action': action,
          if (action == 'audio_out' && devices is List && devices.isNotEmpty)
            'devices': devices,
        };
      case TileKind.obs:
        final action = '${_params['action'] ?? 'stream'}';
        final scene = _obsScene.text.trim(), source = _obsSource.text.trim();
        if ((action == 'scene' || action == 'source') && scene.isEmpty) {
          _toast(t('Chọn hoặc gõ tên cảnh trong OBS'));
          return null;
        }
        if ((action == 'source' || action == 'mute') && source.isEmpty) {
          _toast(t('Chọn hoặc gõ tên nguồn trong OBS'));
          return null;
        }
        return {
          'action': action,
          if (action == 'scene' || action == 'source') 'scene': scene,
          if (action == 'source') 'source': source,
          if (action == 'mute') 'input': source,
        };
      case TileKind.timer:
        final m = int.tryParse(_minutes.text.trim()) ?? 0;
        if (m < 1 || m > 600) {
          _toast(t('Thời gian từ 1 đến 600 phút'));
          return null;
        }
        return {
          'seconds': m * 60,
          'mode': _params['mode'] == 'pomodoro' ? 'pomodoro' : 'countdown',
        };
      case TileKind.stat:
        return {'stat': '${_params['stat'] ?? 'cpuTemp'}'};
      case TileKind.plugin:
        if ('${_params['plugin'] ?? ''}'.isEmpty) {
          _toast(t('Chọn một lệnh plugin'));
          return null;
        }
        return {'plugin': _params['plugin'], 'action': _params['action']};
      default:
        return const {};
    }
  }

  void _save() {
    if ((_kind == TileKind.app || _kind == TileKind.appVolume) &&
        _appId == null) {
      _toast(t('Chọn một ứng dụng trước đã'));
      return;
    }
    final built = _buildParams();
    if (built == null) return;
    final faces = [_icon[0], if (_isToggle) _icon[1]];
    final params = {
      ...built,
      // Ảnh riêng phủ kín cả ô thay vì nằm giữa như icon.
      if (_params['imgFill'] == true && faces.any((i) => imageKeyOf(i) != null))
        'imgFill': true,
    };
    if (_kind == TileKind.macro && _keysOf(0).isEmpty) {
      _toast(t('Nhập ít nhất một tổ hợp phím cho mặt chính'));
      return;
    }
    if (_kind == TileKind.scene && _steps.isEmpty) {
      _toast(t('Thêm ít nhất một ứng dụng cho chế độ này'));
      return;
    }
    if (_isToggle && _kind == TileKind.macro && _keysOf(1).isEmpty) {
      _toast(t('Ô hai trạng thái cần tổ hợp phím cho cả mặt phụ'));
      return;
    }

    Navigator.pop(
      context,
      DeckTile(
        kind: _kind,
        appId: (_kind == TileKind.app || _kind == TileKind.appVolume)
            ? _appId
            : null,
        volumeAction: _kind == TileKind.appVolume ? _volumeAction : null,
        front: _buildFace(0),
        back: _isToggle ? _buildFace(1) : const TileFace(),
        isToggle: _isToggle,
        steps: _kind == TileKind.scene ? _steps : const [],
        params: params,
        span: _span,
        children:
            _kind == TileKind.folder ? widget.tile.children : const [],
      ),
    );
  }

  void _toast(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: DeckColors.tile),
      );

  /// Ô hai trạng thái chỉ có nghĩa với macro và media — bấm để bật, bấm lại
  /// để tắt. Ô mở ứng dụng vốn đã tự đổi trạng thái theo cửa sổ thật.
  bool get _canToggle =>
      _kind == TileKind.macro || _kind == TileKind.media;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DeckColors.bg,
      appBar: AppBar(
        backgroundColor: DeckColors.bg,
        title: Text(t('Sửa ô'), style: const TextStyle(fontSize: 17)),
        actions: [
          if (!widget.tile.isEmpty)
            IconButton(
              tooltip: t('Xoá ô'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => Navigator.pop(context, DeckTile.empty),
            ),
          TextButton(onPressed: _save, child: Text(t('Lưu'))),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            _kindPicker(),
            const SizedBox(height: 16),
            if (_canToggle) _togglePicker(),
            if (_isToggle && _canToggle) ...[
              const SizedBox(height: 14),
              _facePicker(),
            ],
            const SizedBox(height: 16),
            if (_kind == TileKind.app || _kind == TileKind.appVolume)
              _appPicker(),
            if (_kind == TileKind.appVolume) ...[
              const SizedBox(height: 16),
              _volumePicker(),
            ],
            if (_kind.needsAgent12 &&
                context.watch<DeckConnection>().isOnline &&
                !context.watch<DeckConnection>().hasNewTiles)
              _note(
                  t('HeDeck trên máy tính là bản cũ, chưa chạy được loại ô này. Mở HeDeck trên máy tính → Cập nhật.'),
                  DeckColors.warn),
            if (_kind == TileKind.macro) _macroEditor(),
            if (_kind == TileKind.scene) _sceneEditor(),
            if (_kind == TileKind.media) _mediaPicker(),
            if (_kind == TileKind.url) _urlEditor(),
            if (_kind == TileKind.text) _textEditor(),
            if (_kind == TileKind.system) _systemEditor(),
            if (_kind == TileKind.obs) _obsEditor(),
            if (_kind == TileKind.timer) _timerEditor(),
            if (_kind == TileKind.stat) _statEditor(),
            if (_kind == TileKind.plugin) _pluginEditor(),
            if (_kind == TileKind.folder)
              _note(
                  widget.tile.kind == TileKind.folder
                      ? t('Lưu xong, chạm vào thư mục rồi bấm ✎ để thêm, sửa, sắp xếp các ô bên trong.')
                      : t('Thư mục chứa được cả một trang ô con. Lưu xong, chạm để mở rồi bấm ✎ để thêm ô.'),
                  DeckColors.muted),
            const SizedBox(height: 12),
            _spanSwitch(),
            const SizedBox(height: 18),
            TextField(
              controller: _label[_editingFace],
              style: TextStyle(color: DeckColors.text),
              decoration: InputDecoration(
                labelText: _isToggle && _canToggle
                    ? t('Tên hiển thị · {0}', [_editingFace == 0 ? t('mặt chính') : t('mặt phụ')])
                    : t('Tên hiển thị'),
                hintText: t('Để trống thì hiện tên mặc định'),
              ),
            ),
            const SizedBox(height: 18),
            _iconPicker(),
            const SizedBox(height: 18),
            _colorPicker(),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ loại ô

  Widget _kindPicker() {
    Widget chip(TileKind kind, String label, IconData icon) {
      final on = _kind == kind;
      return GestureDetector(
        onTap: () => setState(() {
          _kind = kind;
          if (!_canToggle) _isToggle = false;
          _editingFace = 0;
          if (kind == TileKind.plugin) _loadPlugins();
        }),
        child: Container(
          width: 74,
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: on ? DeckColors.tile : DeckColors.tileDim,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: on ? DeckColors.accent : DeckColors.line,
              width: on ? 1.6 : 0.8,
            ),
          ),
          child: Column(
            children: [
              Icon(icon,
                  size: 19, color: on ? DeckColors.accent : DeckColors.muted),
              const SizedBox(height: 5),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: on ? DeckColors.text : DeckColors.muted,
                      fontSize: 11)),
            ],
          ),
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        chip(TileKind.app, t('Ứng dụng'), Icons.desktop_windows_rounded),
        chip(TileKind.macro, 'Macro', Icons.keyboard_rounded),
        chip(TileKind.media, 'Media', Icons.music_note_rounded),
        chip(TileKind.system, t('Hệ thống'), Icons.tune_rounded),
        chip(TileKind.obs, 'OBS', Icons.videocam_rounded),
        chip(TileKind.url, t('Trang web'), Icons.public_rounded),
        chip(TileKind.text, t('Đoạn văn'), Icons.short_text_rounded),
        chip(TileKind.timer, t('Hẹn giờ'), Icons.timer_rounded),
        chip(TileKind.stat, t('Số liệu'), Icons.thermostat_rounded),
        if (widget.allowFolder)
          chip(TileKind.folder, t('Thư mục'), Icons.folder_rounded),
        chip(TileKind.appVolume, t('Âm lượng'), Icons.volume_up_rounded),
        chip(TileKind.scene, t('Chế độ'), Icons.auto_awesome_rounded),
        chip(TileKind.plugin, 'Plugin', Icons.extension_rounded),
      ],
    );
  }

  // --------------------------------------------------------- hai trạng thái

  Widget _togglePicker() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: DeckColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DeckColors.line, width: 0.8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('Ô hai trạng thái'),
                    style: TextStyle(color: DeckColors.text, fontSize: 14)),
                const SizedBox(height: 2),
                Text(t('Bấm để bật, bấm lại để tắt. Mỗi mặt có icon và màu riêng.'),
                    style: TextStyle(color: DeckColors.muted, fontSize: 11)),
              ],
            ),
          ),
          Switch(
            value: _isToggle,
            activeColor: DeckColors.accent,
            onChanged: (v) => setState(() {
              _isToggle = v;
              if (!v) _editingFace = 0;
            }),
          ),
        ],
      ),
    );
  }

  Widget _facePicker() {
    Widget tab(int index, String label) {
      final on = _editingFace == index;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _editingFace = index),
          child: Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: on ? DeckColors.tile : DeckColors.tileDim,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: on ? DeckColors.swatch(_accent[index]) : DeckColors.line,
                width: on ? 1.6 : 0.8,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(IconLibrary.lookup(_icon[index]) ?? Icons.circle_outlined,
                    size: 16, color: DeckColors.swatch(_accent[index])),
                const SizedBox(width: 7),
                Text(label,
                    style: TextStyle(
                        color: on ? DeckColors.text : DeckColors.muted,
                        fontSize: 12)),
              ],
            ),
          ),
        ),
      );
    }

    return Row(children: [tab(0, t('Mặt chính')), tab(1, t('Mặt phụ'))]);
  }

  // ----------------------------------------------------------- chọn ứng dụng

  Widget _appPicker() {
    final conn = context.watch<DeckConnection>();
    final q = _search.toLowerCase();
    final apps = conn.catalog
        .where((a) => q.isEmpty || a.name.toLowerCase().contains(q))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _search = v),
                style: TextStyle(color: DeckColors.text),
                decoration: InputDecoration(
                  hintText: t('Tìm ứng dụng trên thiết bị'),
                  prefixIcon: Icon(Icons.search_rounded,
                      size: 18, color: DeckColors.muted),
                ),
              ),
            ),
            IconButton(
              tooltip: t('Quét lại Start Menu'),
              icon: Icon(Icons.refresh_rounded, color: DeckColors.muted),
              onPressed: conn.isOnline ? conn.rescan : null,
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: conn.isOnline
                ? () async {
                    final id = await _pickRunning();
                    if (id != null && mounted) setState(() => _appId = id);
                  }
                : null,
            icon: const Icon(Icons.web_asset_rounded, size: 18),
            label: Text(t('Chọn từ cửa sổ đang mở trên PC')),
          ),
        ),
        const SizedBox(height: 10),
        if (!conn.isOnline)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(t('Chưa kết nối tới thiết bị nên không lấy được danh sách.'),
                style: TextStyle(color: DeckColors.muted, fontSize: 13)),
          )
        else if (conn.catalogLoading && conn.catalog.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Row(
              children: [
                SizedBox(
                  height: 14,
                  width: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: DeckColors.muted),
                ),
                const SizedBox(width: 10),
                Text(t('Đang lấy danh sách từ thiết bị…'),
                    style: TextStyle(color: DeckColors.muted, fontSize: 13)),
              ],
            ),
          )
        else if (conn.catalog.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              t('Máy tính chưa gửi được danh sách ứng dụng. Bấm nút làm mới bên phải, hoặc xem cửa sổ HeDeck trên máy tính có báo lỗi không.'),
              style:
                  TextStyle(color: DeckColors.muted, fontSize: 13, height: 1.4),
            ),
          )
        else if (apps.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(t('Không có ứng dụng nào khớp.'),
                style: TextStyle(color: DeckColors.muted, fontSize: 13)),
          )
        else
          Container(
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(
              color: DeckColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: DeckColors.line, width: 0.8),
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: apps.length,
              itemBuilder: (_, i) {
                final app = apps[i];
                final on = app.id == _appId;
                return ListTile(
                  dense: true,
                  leading: app.icon != null
                      ? AppIcon(
                          bytes: app.icon!,
                          cacheKey: app.iconKey,
                          size: 26,
                          nativePixels: app.iconNative,
                        )
                      : Icon(Icons.apps_rounded,
                          size: 22, color: DeckColors.muted),
                  title: Text(app.name,
                      style: TextStyle(
                          color: on ? DeckColors.accent : DeckColors.text,
                          fontSize: 14)),
                  subtitle: Text(app.exe,
                      style: TextStyle(
                          color: DeckColors.muted, fontSize: 11)),
                  trailing: on
                      ? Icon(Icons.check_rounded,
                          size: 18, color: DeckColors.accent)
                      : null,
                  onTap: () => setState(() => _appId = app.id),
                );
              },
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------- âm lượng riêng

  Widget _volumePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t('Ô này làm gì với âm lượng của app đó'),
            style: TextStyle(color: DeckColors.muted, fontSize: 12)),
        const SizedBox(height: 8),
        Row(
          children: appVolumeLabels.entries.map((e) {
            final on = _volumeAction == e.key;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _volumeAction = e.key),
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: on ? DeckColors.tile : DeckColors.tileDim,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: on ? DeckColors.accent : DeckColors.line,
                      width: on ? 1.6 : 0.8,
                    ),
                  ),
                  child: Text(
                    switch (e.key) {
                      'up' => t('Tăng 5%'),
                      'down' => t('Giảm 5%'),
                      _ => t('Tắt tiếng'),
                    },
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: on ? DeckColors.text : DeckColors.muted,
                        fontSize: 12),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------ macro

  Widget _macroEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _macro[_editingFace],
          minLines: 2,
          maxLines: 8,
          style: TextStyle(color: DeckColors.text, fontFamily: 'monospace'),
          decoration: InputDecoration(
            labelText: _isToggle
                ? t('Các bước · {0}', [_editingFace == 0 ? t('mặt chính') : t('mặt phụ')])
                : t('Các bước'),
            hintText: 'ctrl+c\nwait:300\ntext:xin chào',
            helperText: t('Mỗi dòng một bước: tổ hợp phím, wait:500 (chờ 0,5 giây), text:đoạn chữ'),
            helperMaxLines: 2,
            helperStyle:
                TextStyle(color: DeckColors.muted, fontSize: 11),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed: () => _appendStep('wait:500'),
              icon: const Icon(Icons.hourglass_bottom_rounded, size: 16),
              label: Text(t('Thêm bước chờ')),
            ),
            TextButton.icon(
              onPressed: () => _appendStep('text:'),
              icon: const Icon(Icons.short_text_rounded, size: 16),
              label: Text(t('Thêm bước gõ chữ')),
            ),
            TextButton.icon(
              onPressed: _recording ? null : _recordMacro,
              icon: _recording
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(Icons.fiber_manual_record_rounded,
                      size: 16, color: DeckColors.danger),
              label: Text(_recording
                  ? t('Đang ghi — gõ trên máy tính, Esc để dừng')
                  : t('Ghi từ bàn phím máy tính')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _macroPresets.entries
              .map(
                (e) => GestureDetector(
                  onTap: () => setState(() {
                    _macro[_editingFace].text = e.value.$1;
                    if (_label[_editingFace].text.isEmpty) {
                      _label[_editingFace].text = e.key;
                    }
                    if (_icon[_editingFace].isEmpty) {
                      _icon[_editingFace] = e.value.$2;
                    }
                  }),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: DeckColors.tile,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: DeckColors.line, width: 0.8),
                    ),
                    child: Text(e.key,
                        style: TextStyle(
                            color: DeckColors.text, fontSize: 12)),
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  // --------------------------------------------------------------- chế độ

  Widget _sceneEditor() {
    final conn = context.watch<DeckConnection>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t('Bấm ô là chạy lần lượt từ trên xuống. "Mở" bỏ qua app đã chạy sẵn, "Đóng" tắt hẳn app.'),
          style: TextStyle(color: DeckColors.muted, fontSize: 12, height: 1.4),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < _steps.length; i++) _stepRow(conn, i),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _addStep(fromRunning: false),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(t('Thêm ứng dụng')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: conn.isOnline
                    ? () => _addStep(fromRunning: true)
                    : null,
                icon: const Icon(Icons.web_asset_rounded, size: 18),
                label: Text(t('Từ cửa sổ đang mở')),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stepRow(DeckConnection conn, int i) {
    final step = _steps[i];
    final app = conn.catalogById[step.appId];
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: DeckColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DeckColors.line, width: 0.8),
      ),
      child: Row(
        children: [
          Text('${i + 1}',
              style: TextStyle(color: DeckColors.muted, fontSize: 12)),
          const SizedBox(width: 10),
          if (app?.icon != null)
            AppIcon(
                bytes: app!.icon!,
                cacheKey: app.iconKey,
                size: 22,
                nativePixels: app.iconNative)
          else
            Icon(Icons.apps_rounded, size: 20, color: DeckColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              app?.name ?? t('App không còn trên thiết bị'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: app == null ? DeckColors.danger : DeckColors.text,
                  fontSize: 13),
            ),
          ),
          // Mở / Đóng: chạm để đổi.
          GestureDetector(
            onTap: () => setState(() =>
                _steps[i] = SceneStep(step.appId, close: !step.close)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: (step.close ? DeckColors.danger : DeckColors.live)
                    .withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(step.close ? t('Đóng') : t('Mở'),
                  style: TextStyle(
                      color: step.close ? DeckColors.danger : DeckColors.live,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
          ),
          IconButton(
            tooltip: t('Bỏ bước này'),
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.remove_circle_outline_rounded,
                size: 18, color: DeckColors.muted),
            onPressed: () => setState(() => _steps.removeAt(i)),
          ),
        ],
      ),
    );
  }

  Future<void> _addStep({required bool fromRunning}) async {
    final id = fromRunning ? await _pickRunning() : await _pickCatalogApp();
    if (id == null || !mounted) return;
    setState(() => _steps.add(SceneStep(id)));
  }

  /// Chọn một app trong danh sách đã quét. Trả về app_id.
  Future<String?> _pickCatalogApp() {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: DeckColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const CatalogPickerSheet(),
    );
  }

  /// Chọn một chương trình đang mở trên thiết bị. Chưa có trong danh sách thì
  /// nhờ agent thêm vào trước. Trả về app_id.
  Future<String?> _pickRunning() {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: DeckColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const RunningPickerSheet(),
    );
  }

  void _appendStep(String step) {
    final c = _macro[_editingFace];
    final text = c.text.trimRight();
    setState(() {
      c.text = text.isEmpty ? step : '$text\n$step';
      c.selection = TextSelection.collapsed(offset: c.text.length);
    });
  }

  Future<void> _recordMacro() async {
    final conn = context.read<DeckConnection>();
    if (!conn.isOnline || !conn.hasNewTiles) {
      _toast(t('Cần kết nối HeDeck bản mới trên máy tính'));
      return;
    }
    setState(() => _recording = true);
    try {
      final steps = await conn.recordMacro();
      if (!mounted) return;
      if (steps.isEmpty) {
        _toast(t('Chưa ghi được phím nào'));
      } else {
        setState(() => _macro[_editingFace].text = steps.join('\n'));
      }
    } catch (e) {
      if (mounted) _toast(e.toString().replaceFirst(RegExp(r'^\w+Error: '), ''));
    } finally {
      if (mounted) setState(() => _recording = false);
    }
  }

  Widget _note(String text, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text,
            style: TextStyle(color: color, fontSize: 12, height: 1.4)),
      );

  /// Danh sách chọn một (radio) dùng chung cho các trình sửa mới.
  Widget _radios(Map<String, String> options, String current,
      void Function(String) onPick) {
    return Column(
      children: options.entries.map((e) {
        final on = current == e.key;
        return InkWell(
          onTap: () => setState(() => onPick(e.key)),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
            child: Row(
              children: [
                Icon(
                    on
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: on ? DeckColors.accent : DeckColors.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(e.value,
                      style: TextStyle(
                          color: on ? DeckColors.text : DeckColors.muted,
                          fontSize: 14)),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _spanSwitch() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
      decoration: BoxDecoration(
        color: DeckColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DeckColors.line, width: 0.8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('Ô rộng (2 ô)'),
                    style: TextStyle(color: DeckColors.text, fontSize: 14)),
                Text(t('Chiếm cả ô bên phải — hợp với nhạc, đồng hồ, số liệu'),
                    style: TextStyle(color: DeckColors.muted, fontSize: 11)),
              ],
            ),
          ),
          Switch(
            value: _span == 2,
            activeThumbColor: DeckColors.accent,
            onChanged: (v) => setState(() => _span = v ? 2 : 1),
          ),
        ],
      ),
    );
  }

  Widget _urlEditor() => TextField(
        controller: _url,
        keyboardType: TextInputType.url,
        style: TextStyle(color: DeckColors.text),
        decoration: InputDecoration(
          labelText: t('Địa chỉ web'),
          hintText: 'youtube.com',
          helperText: t('Mở bằng trình duyệt mặc định trên máy tính'),
          helperStyle: TextStyle(color: DeckColors.muted, fontSize: 11),
        ),
      );

  Widget _textEditor() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _text,
            minLines: 2,
            maxLines: 6,
            style: TextStyle(color: DeckColors.text),
            decoration: InputDecoration(
              labelText: t('Đoạn văn cần gõ'),
              hintText: t('Email, địa chỉ, câu trả lời mẫu…'),
              helperText: t('Gõ vào ô đang chọn trên máy tính, có dấu tiếng Việt'),
              helperStyle: TextStyle(color: DeckColors.muted, fontSize: 11),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _params['enter'] == true,
            activeThumbColor: DeckColors.accent,
            title: Text(t('Bấm Enter sau khi gõ'),
                style: TextStyle(color: DeckColors.text, fontSize: 14)),
            onChanged: (v) => setState(() => _params['enter'] = v),
          ),
        ],
      );

  Widget _systemEditor() {
    final action = '${_params['action'] ?? 'mic'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _radios(systemLabels, action, (v) {
          _params['action'] = v;
          if (_label[0].text.isEmpty) {
            _icon[0] = switch (v) {
              'mic' => 'mic',
              'audio_out' => 'headset',
              'brightness_up' => 'brightness',
              'brightness_down' => 'moon',
              _ => 'sun',
            };
          }
        }),
        if (action == 'audio_out')
          ValueListenableBuilder<SystemState?>(
            valueListenable: _conn.system,
            builder: (context, st, _) {
              final outs = st?.outputs ?? const [];
              final picked = ((_params['devices'] as List?) ?? const [])
                  .map((e) => '$e')
                  .toSet();
              if (outs.isEmpty) {
                return _note(
                    t('Mỗi lần bấm chuyển sang thiết bị phát kế tiếp. Kết nối máy tính để chọn đúng loa và tai nghe muốn đổi qua lại.'),
                    DeckColors.muted);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
                    child: Text(
                        t('Đổi vòng giữa (bỏ trống = tất cả):'),
                        style:
                            TextStyle(color: DeckColors.muted, fontSize: 12)),
                  ),
                  for (final (id, name, def) in outs)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: picked.contains(id),
                      title: Text(name,
                          style:
                              TextStyle(color: DeckColors.text, fontSize: 13)),
                      subtitle: def
                          ? Text(t('Đang dùng'),
                              style: TextStyle(
                                  color: DeckColors.live, fontSize: 11))
                          : null,
                      onChanged: (v) => setState(() {
                        final next = {...picked};
                        v == true ? next.add(id) : next.remove(id);
                        _params['devices'] = next.toList();
                      }),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _obsEditor() {
    final action = '${_params['action'] ?? 'stream'}';
    return ValueListenableBuilder<ObsState?>(
      valueListenable: _conn.obs,
      builder: (context, o, _) {
        final connected = o?.connected ?? false;
        Widget pickList(List<String> names, TextEditingController c) {
          if (names.isEmpty) return const SizedBox.shrink();
          return Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final n in names)
                ChoiceChip(
                  label: Text(n, style: const TextStyle(fontSize: 12)),
                  selected: c.text == n,
                  onSelected: (_) => setState(() {
                    c.text = n;
                    if (_label[0].text.isEmpty) _label[0].text = n;
                  }),
                ),
            ],
          );
        }

        final scene = _obsScene.text;
        final sources = [
          for (final k in (o?.items.keys ?? const <String>[]))
            if (k.startsWith('$scene|')) k.substring(scene.length + 1),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _obsStatus(o),
            _radios(obsLabels, action, (v) {
              _params['action'] = v;
              if (_icon[0].isEmpty) {
                _icon[0] = switch (v) {
                  'stream' => 'live',
                  'record' => 'record',
                  'mute' => 'mic',
                  'source' => 'layers',
                  _ => 'scene',
                };
              }
            }),
            if (action == 'scene' || action == 'source') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _obsScene,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: DeckColors.text),
                decoration: InputDecoration(labelText: t('Tên cảnh')),
              ),
              const SizedBox(height: 8),
              if (connected) pickList(o!.scenes, _obsScene),
            ],
            if (action == 'source' || action == 'mute') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _obsSource,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: DeckColors.text),
                decoration: InputDecoration(
                    labelText: action == 'mute'
                        ? t('Tên nguồn âm thanh')
                        : t('Tên nguồn')),
              ),
              const SizedBox(height: 8),
              if (connected)
                pickList(action == 'mute' ? o!.inputs.keys.toList() : sources,
                    _obsSource),
            ],
          ],
        );
      },
    );
  }

  /// Dòng trạng thái kết nối OBS và nút thiết lập (địa chỉ, mật khẩu).
  Widget _obsStatus(ObsState? o) {
    final conn = _conn;
    final ok = o?.connected ?? false;
    final text = !conn.isOnline
        ? t('Chưa kết nối máy tính')
        : (o == null
            ? t('Đang hỏi OBS…')
            : (ok
                ? t('Đã kết nối OBS · {0} cảnh', [o.scenes.length])
                : (o.error.isEmpty ? t('Chưa kết nối OBS') : t(o.error))));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: DeckColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DeckColors.line, width: 0.8),
      ),
      child: Row(
        children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
              size: 18, color: ok ? DeckColors.live : DeckColors.warn),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    color: DeckColors.text, fontSize: 12, height: 1.35)),
          ),
          TextButton(
            onPressed: conn.isOnline && conn.hasNewTiles
                ? () => _obsSettings(o)
                : null,
            child: Text(t('Thiết lập')),
          ),
        ],
      ),
    );
  }

  Future<void> _obsSettings(ObsState? o) async {
    final host = TextEditingController(text: o?.host ?? '127.0.0.1');
    final port = TextEditingController(text: '${o?.port ?? 4455}');
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DeckColors.surface,
        title: Text(t('Kết nối OBS'),
            style: TextStyle(color: DeckColors.text, fontSize: 17)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('Trong OBS: Tools → WebSocket Server Settings → bật Enable WebSocket server. Bấm Show Connect Info để xem mật khẩu.'),
                style: TextStyle(
                    color: DeckColors.muted, fontSize: 12, height: 1.4),
              ),
              TextField(
                  controller: host,
                  style: TextStyle(color: DeckColors.text),
                  decoration: InputDecoration(labelText: t('Máy chạy OBS'))),
              TextField(
                  controller: port,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: DeckColors.text),
                  decoration: InputDecoration(labelText: t('Cổng'))),
              TextField(
                  controller: pass,
                  obscureText: true,
                  style: TextStyle(color: DeckColors.text),
                  decoration: InputDecoration(
                      labelText: t('Mật khẩu'),
                      helperText: o?.hasPassword == true
                          ? t('Để trống thì xoá mật khẩu đã lưu')
                          : null)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Huỷ'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('Lưu'))),
        ],
      ),
    );
    if (ok == true) {
      _conn.obsConfig(host.text.trim().isEmpty ? '127.0.0.1' : host.text.trim(),
          int.tryParse(port.text.trim()) ?? 4455, pass.text);
    }
    host.dispose();
    port.dispose();
    pass.dispose();
  }

  Widget _timerEditor() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _minutes,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: DeckColors.text),
                  decoration: InputDecoration(labelText: t('Số phút')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final m in const [5, 15, 25, 45, 60])
                      ActionChip(
                        label: Text('$m′', style: const TextStyle(fontSize: 12)),
                        onPressed: () => setState(() => _minutes.text = '$m'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _params['mode'] == 'pomodoro',
            activeThumbColor: DeckColors.accent,
            title: Text('Pomodoro',
                style: TextStyle(color: DeckColors.text, fontSize: 14)),
            subtitle: Text(t('Hết giờ làm tự nghỉ 5 phút rồi vào lượt mới'),
                style: TextStyle(color: DeckColors.muted, fontSize: 11)),
            onChanged: (v) =>
                setState(() => _params['mode'] = v ? 'pomodoro' : 'countdown'),
          ),
          _note(
              t('Chạm ô: chạy / tạm dừng. Giữ ô lúc đang dừng: đặt lại. Đồng hồ chạy ngay trên điện thoại.'),
              DeckColors.muted),
        ],
      );

  Widget _statEditor() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _radios(statLabels, '${_params['stat'] ?? 'cpuTemp'}',
              (v) => _params['stat'] = v),
          _note(
              t('Nhiệt độ cần LibreHardwareMonitor, FPS cần RivaTuner chạy trên máy tính (xem màn hình Hiệu năng).'),
              DeckColors.muted),
        ],
      );

  Widget _pluginEditor() {
    final future = _plugins;
    if (future == null) {
      return _note(
          t('Kết nối HeDeck bản mới trên máy tính để xem các plugin.'),
          DeckColors.muted);
    }
    return FutureBuilder<List<PluginAction>>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) {
          return _note(t('Không lấy được danh sách plugin: {0}', [snap.error]),
              DeckColors.danger);
        }
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final list = snap.data!;
        if (list.isEmpty) {
          return _note(
              t('Máy tính chưa có plugin nào. Chép tệp .py vào thư mục .hedeck\\plugins trong thư mục người dùng (xem PLUGIN.md).'),
              DeckColors.muted);
        }
        final current = '${_params['plugin'] ?? ''}|${_params['action'] ?? ''}';
        return _radios(
          {for (final a in list) '${a.plugin}|${a.id}': '${a.pluginName} · ${a.label}'},
          current,
          (v) {
            final i = v.indexOf('|');
            _params['plugin'] = v.substring(0, i);
            _params['action'] = v.substring(i + 1);
            final a = list.firstWhere((x) => '${x.plugin}|${x.id}' == v);
            if (_label[0].text.isEmpty) _label[0].text = a.label;
            if (_icon[0].isEmpty && a.icon.isNotEmpty) _icon[0] = a.icon;
          },
        );
      },
    );
  }

  // ------------------------------------------------------------------ media

  Widget _mediaPicker() {
    return Column(
      children: mediaLabels.entries.map((e) {
        final on = _media[_editingFace] == e.key;
        return InkWell(
          onTap: () => setState(() => _media[_editingFace] = e.key),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
              children: [
                Icon(
                  on
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: on ? DeckColors.accent : DeckColors.muted,
                ),
                const SizedBox(width: 12),
                Text(e.value,
                    style: TextStyle(
                      color: on ? DeckColors.text : DeckColors.muted,
                      fontSize: 14,
                    )),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ------------------------------------------------------------- chọn icon

  /// Chọn ảnh hoặc GIF trong điện thoại làm icon.
  Future<void> _pickImage() async {
    // Trình duyệt chỉ cho mở trình chọn ảnh ngay trong cú chạm: đừng chờ gì
    // trước dòng này.
    final picking = pickImage(maxSide: 320, keepGif: true);
    final images = context.read<DeckConnection>().images;
    final face = _editingFace;
    try {
      final bytes = await picking;
      if (bytes == null) return;
      final key = await images.add(bytes);
      if (mounted) setState(() => _icon[face] = 'img:$key');
    } catch (e) {
      debugPrint('HeDeck: không lấy được ảnh ($e)');
      if (mounted) _toast(t('Không mở được ảnh này'));
    }
  }

  Widget _iconPicker() {
    final chosen = _icon[_editingFace];
    final image = imageKeyOf(chosen);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Icon',
                  style: TextStyle(color: DeckColors.muted, fontSize: 12)),
            ),
            if (chosen.isNotEmpty)
              GestureDetector(
                onTap: () => setState(() => _icon[_editingFace] = ''),
                child: Text(t('Dùng icon mặc định'),
                    style: TextStyle(color: DeckColors.accent, fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: _openIconSheet,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: DeckColors.tile,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: DeckColors.line, width: 0.8),
            ),
            child: Row(
              children: [
                if (image != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: CustomImage(image,
                        width: 30, height: 30, fit: BoxFit.cover),
                  )
                else
                  Icon(
                    IconLibrary.lookup(chosen) ?? Icons.image_search_rounded,
                    size: 26,
                    color: chosen.isEmpty
                        ? DeckColors.muted
                        : DeckColors.swatch(_accent[_editingFace]),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    image != null
                        ? t('Ảnh của bạn')
                        : chosen.isEmpty
                            ? t('Chọn từ {0} icon', [IconLibrary.count])
                            : chosen,
                    style: TextStyle(
                      color: chosen.isEmpty ? DeckColors.muted : DeckColors.text,
                      fontSize: 13,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded,
                    size: 20, color: DeckColors.muted),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _pickImage,
          icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
          label: Text(t('Dùng ảnh hoặc GIF của bạn')),
        ),
        if (image != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(t('Phủ kín cả ô'),
                style: TextStyle(color: DeckColors.text, fontSize: 13)),
            subtitle: Text(t('Tắt thì ảnh nằm giữa ô như icon'),
                style: TextStyle(color: DeckColors.muted, fontSize: 11)),
            value: _params['imgFill'] == true,
            onChanged: (v) => setState(() => _params['imgFill'] = v),
          ),
      ],
    );
  }

  Future<void> _openIconSheet() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: DeckColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _IconSheet(current: _icon[_editingFace]),
    );
    if (picked != null && mounted) {
      setState(() => _icon[_editingFace] = picked);
    }
  }

  // -------------------------------------------------------------- chọn màu

  Widget _colorPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('Màu nhấn'),
            style: TextStyle(color: DeckColors.muted, fontSize: 12)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: List.generate(
            DeckColors.swatches.length,
            (i) => GestureDetector(
              onTap: () => setState(() => _accent[_editingFace] = i),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: DeckColors.swatch(i),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _accent[_editingFace] == i
                        ? DeckColors.text
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Danh sách chương trình đang có cửa sổ trên thiết bị, giống thanh taskbar.
class RunningPickerSheet extends StatefulWidget {
  const RunningPickerSheet({super.key});

  @override
  State<RunningPickerSheet> createState() => _RunningSheetState();
}

class _RunningSheetState extends State<RunningPickerSheet> {
  late Future<List<RunningProgram>> _list;
  String? _adopting;
  String? _error;

  @override
  void initState() {
    super.initState();
    _list = context.read<DeckConnection>().listRunning();
  }

  Future<void> _choose(RunningProgram p) async {
    if (p.appId != null) {
      Navigator.pop(context, p.appId);
      return;
    }
    setState(() {
      _adopting = p.token;
      _error = null;
    });
    try {
      final id = await context.read<DeckConnection>().adopt(p.token);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _adopting = null;
        _error = e.toString().replaceFirst(RegExp(r'^\w+Error: '), '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      expand: false,
      builder: (context, controller) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(t('Đang mở trên PC'),
                style: TextStyle(
                    color: DeckColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              t('Mở app trên PC trước rồi chọn ở đây. App chưa có trong danh sách sẽ được thêm và giữ lại cả khi quét lại.'),
              style:
                  TextStyle(color: DeckColors.muted, fontSize: 11, height: 1.4),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(_error!,
                  style:
                      TextStyle(color: DeckColors.danger, fontSize: 12)),
            ),
          Expanded(
            child: FutureBuilder<List<RunningProgram>>(
              future: _list,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Text(t('Không lấy được danh sách: {0}', [snap.error]),
                        style: TextStyle(
                            color: DeckColors.muted, fontSize: 13)),
                  );
                }
                if (!snap.hasData) {
                  return Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: DeckColors.muted),
                  );
                }
                final items = snap.data!;
                if (items.isEmpty) {
                  return Center(
                    child: Text(t('Không thấy cửa sổ nào đang mở'),
                        style:
                            TextStyle(color: DeckColors.muted, fontSize: 13)),
                  );
                }
                return ListView.builder(
                  controller: controller,
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final p = items[i];
                    final busy = _adopting == p.token;
                    return ListTile(
                      enabled: _adopting == null,
                      leading: p.icon != null
                          ? AppIcon(
                              bytes: p.icon!,
                              cacheKey: p.iconKey,
                              size: 28,
                              nativePixels: p.iconNative)
                          : Icon(Icons.web_asset_rounded,
                              size: 24, color: DeckColors.muted),
                      title: Text(p.name,
                          style: TextStyle(
                              color: DeckColors.text, fontSize: 14)),
                      subtitle: Text(
                        p.windows > 1
                            ? t('{0} cửa sổ · {1}', [p.windows, p.exe])
                            : (p.title.isEmpty ? p.exe : p.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: DeckColors.muted, fontSize: 11),
                      ),
                      trailing: busy
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: DeckColors.muted))
                          : (p.appId != null
                              ? Text(t('Đã có'),
                                  style: TextStyle(
                                      color: DeckColors.live, fontSize: 11))
                              : Icon(Icons.add_rounded,
                                  size: 20, color: DeckColors.accent)),
                      onTap: () => _choose(p),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Chọn nhanh một app trong danh sách đã quét, có ô tìm.
class CatalogPickerSheet extends StatefulWidget {
  const CatalogPickerSheet({super.key});

  @override
  State<CatalogPickerSheet> createState() => _CatalogSheetState();
}

class _CatalogSheetState extends State<CatalogPickerSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final conn = context.watch<DeckConnection>();
    final q = _q.toLowerCase();
    final apps = conn.catalog
        .where((a) => q.isEmpty || a.name.toLowerCase().contains(q))
        .toList();
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      expand: false,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              style: TextStyle(color: DeckColors.text),
              decoration: InputDecoration(
                hintText: t('Tìm ứng dụng trên thiết bị'),
                prefixIcon: Icon(Icons.search_rounded,
                    size: 18, color: DeckColors.muted),
              ),
            ),
          ),
          Expanded(
            child: apps.isEmpty
                ? Center(
                    child: Text(t('Không có ứng dụng nào'),
                        style:
                            TextStyle(color: DeckColors.muted, fontSize: 13)))
                : ListView.builder(
                    controller: controller,
                    itemCount: apps.length,
                    itemBuilder: (_, i) {
                      final app = apps[i];
                      return ListTile(
                        dense: true,
                        leading: app.icon != null
                            ? AppIcon(
                                bytes: app.icon!,
                                cacheKey: app.iconKey,
                                size: 26,
                                nativePixels: app.iconNative)
                            : Icon(Icons.apps_rounded,
                                size: 22, color: DeckColors.muted),
                        title: Text(app.name,
                            style: TextStyle(
                                color: DeckColors.text, fontSize: 14)),
                        onTap: () => Navigator.pop(context, app.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Bảng chọn icon, có ô tìm và chia theo nhóm.
class _IconSheet extends StatefulWidget {
  final String current;
  const _IconSheet({required this.current});

  @override
  State<_IconSheet> createState() => _IconSheetState();
}

class _IconSheetState extends State<_IconSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final searching = _query.trim().isNotEmpty;
    final results = searching ? IconLibrary.search(_query) : const [];

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.92,
      minChildSize: 0.5,
      expand: false,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => _query = v),
              style: TextStyle(color: DeckColors.text),
              decoration: InputDecoration(
                hintText: t('Tìm icon: micro, ghi hình, khoá…'),
                prefixIcon: Icon(Icons.search_rounded,
                    size: 18, color: DeckColors.muted),
              ),
            ),
          ),
          Expanded(
            child: searching
                ? _grid(results.cast<(String, String)>(), controller)
                : ListView(
                    controller: controller,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    children: [
                      for (final group in IconLibrary.groups.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(2, 12, 0, 8),
                          child: Text(t(group.key),
                              style: TextStyle(
                                  color: DeckColors.muted, fontSize: 12)),
                        ),
                        _wrap(group.value),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _grid(List<(String, String)> items, ScrollController controller) {
    if (items.isEmpty) {
      return Center(
        child: Text(t('Không tìm thấy icon nào'),
            style: TextStyle(color: DeckColors.muted, fontSize: 13)),
      );
    }
    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      children: [_wrap(items)],
    );
  }

  Widget _wrap(List<(String, String)> items) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: items.map((e) {
        final on = e.$1 == widget.current;
        return GestureDetector(
          onTap: () => Navigator.pop(context, e.$1),
          child: Tooltip(
            message: t(e.$2),
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: DeckColors.tile,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: on ? DeckColors.accent : DeckColors.line,
                  width: on ? 1.8 : 0.8,
                ),
              ),
              child: Icon(IconLibrary.lookup(e.$1),
                  size: 26,
                  color: on ? DeckColors.accent : DeckColors.text),
            ),
          ),
        );
      }).toList(),
    );
  }
}
