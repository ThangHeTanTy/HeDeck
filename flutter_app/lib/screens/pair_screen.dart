import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../services/deck_connection.dart';
import '../services/discovery.dart';
import '../services/platform/link_io.dart'
    if (dart.library.js_interop) '../services/platform/link_web.dart';
import '../services/link_restore.dart';
import '../services/store.dart';
import '../theme.dart';
import '../widgets/lang_picker.dart';

class PairScreen extends StatefulWidget {
  const PairScreen({super.key});

  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '8787');
  final _code = TextEditingController();

  List<FoundHost> _found = [];
  bool _scanning = false;
  bool _connecting = false;
  String? _error;
  String _fingerprint = '';

  @override
  void initState() {
    super.initState();
    // Bản web: mã QR trên cửa sổ agent mở trang kèm mã ghép cặp
    // (…/#ghep=123456). Có mã thì điền sẵn và ghép luôn, khỏi phải gõ.
    final code = pairCodeFromLink();
    if (code != null) _code.text = code;
    _scan().then((_) {
      if (code != null && mounted && _host.text.isNotEmpty) _connect();
    });
    _loadFingerprint();
  }

  /// Tên agent ghi lại cho điện thoại này, hiện trong cửa sổ agent.
  static String _deviceName() {
    if (!kIsWeb) return t('Điện thoại Android');
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => t('iPhone / iPad (web)'),
      TargetPlatform.android => t('Android (web)'),
      _ => t('Trình duyệt web'),
    };
  }

  /// Vân tay khoá của chính máy này. Hiện lên để biết khoá có tồn tại không —
  /// nếu trống thì lỗi nằm ở khâu tạo khoá chứ không phải ở kết nối.
  Future<void> _loadFingerprint() async {
    final identity = context.read<DeckConnection>().identity;
    try {
      await identity.ensureReady();
    } catch (_) {
      // Lỗi sẽ hiện ra khi bấm Ghép cặp, ở đây chỉ cần biết có hay không.
    }
    final fp = await identity.fingerprint();
    if (mounted) setState(() => _fingerprint = fp);
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _error = null;
    });
    final hosts = await discoverHosts();
    if (!mounted) return;
    setState(() {
      _found = hosts;
      _scanning = false;
      if (hosts.length == 1 && _host.text.isEmpty) {
        _host.text = hosts.first.ip;
        _port.text = '${hosts.first.port}';
      }
    });
  }

  Future<void> _connect() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? 8787;
    final code = _code.text.trim();

    if (host.isEmpty) {
      setState(() =>
          _error = t('Nhập địa chỉ IP hiện trên cửa sổ HeDeck ở máy tính'));
      return;
    }
    if (code.length != 6) {
      setState(() => _error = t('Mã ghép cặp gồm 6 chữ số'));
      return;
    }

    setState(() {
      _connecting = true;
      _error = null;
    });

    final store = context.read<Store>();
    final conn = context.read<DeckConnection>();
    try {
      final result = await conn.pair(
        host: host,
        port: port,
        code: code,
        deviceId: store.deviceId,
        deviceName: _deviceName(),
      );
      await store.savePairing(
        host: host,
        port: port,
        deviceId: result.deviceId,
        hostName: result.hostName,
        fingerprint: result.fingerprint,
      );
      // Bản web: ghi vé khôi phục vào đường link, để biểu tượng ngoài Màn
      // hình chính (bộ nhớ riêng) khỏi đòi ghép cặp lại.
      await saveRestoreLink();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      // Không tự đẩy màn hình: gốc app theo dõi trạng thái ghép cặp và tự
      // chuyển sang deck. Một nơi quyết định thì không bao giờ lệch nhau.
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = conn.lastError ?? t('Không ghép cặp được. Kiểm tra IP và mã.');
        _connecting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Chưa ghép cặp thì chưa vào được menu tuỳ chọn, nên đổi
                  // ngôn ngữ phải có ngay ở đây.
                  Align(
                    alignment: Alignment.centerRight,
                    child: LangToggle(
                      current: context.watch<Store>().lang,
                      onPick: context.read<Store>().setLang,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t('Kết nối tới thiết bị'),
                    style: TextStyle(
                        color: DeckColors.text,
                        fontSize: 22,
                        fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t('Mở HeDeck trên máy tính Windows, rồi nhập địa chỉ và mã 6 số hiện trên cửa sổ đó.'),
                    style: TextStyle(
                        color: DeckColors.muted, fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    kIsWeb
                        ? t('Quét mã QR trên cửa sổ HeDeck ở máy tính là ghép cặp luôn, khỏi phải gõ mã.')
                        : t('Dùng máy ảo Android? Chạy adb reverse tcp:8787 tcp:8787 rồi nhập 127.0.0.1.'),
                    style: TextStyle(
                        color: DeckColors.muted, fontSize: 12, height: 1.5),
                  ),
                  // Đang ghép thêm máy tính: cho quay lại máy đã có.
                  for (final pc in context.watch<Store>().otherPcs)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton.icon(
                        onPressed: _connecting
                            ? null
                            : () async {
                                final conn = context.read<DeckConnection>();
                                final store = context.read<Store>();
                                await conn.stop();
                                conn.resetForNewPc();
                                await store.switchPc(pc.id);
                              },
                        icon: const Icon(Icons.computer_rounded, size: 18),
                        label: Text(t('Quay lại {0}',
                            [pc.name.isEmpty ? t('máy tính') : pc.name])),
                      ),
                    ),
                  const SizedBox(height: 20),
                  _discoveryBlock(),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _host,
                          keyboardType: TextInputType.url,
                          style: TextStyle(color: DeckColors.text),
                          decoration: InputDecoration(
                            labelText: t('Địa chỉ IP'),
                            hintText: '192.168.1.12',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _port,
                          keyboardType: TextInputType.number,
                          style: TextStyle(color: DeckColors.text),
                          decoration: InputDecoration(labelText: t('Cổng')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    style: TextStyle(
                        color: DeckColors.text, fontSize: 20, letterSpacing: 8),
                    decoration: InputDecoration(
                      labelText: t('Mã ghép cặp'),
                      counterText: '',
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(Icons.error_outline_rounded,
                            size: 16, color: DeckColors.danger),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_error!,
                              style: TextStyle(
                                  color: DeckColors.danger, fontSize: 13)),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(
                        _fingerprint.isEmpty
                            ? Icons.error_outline_rounded
                            : Icons.verified_user_rounded,
                        size: 13,
                        color: _fingerprint.isEmpty
                            ? DeckColors.danger
                            : DeckColors.live,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _fingerprint.isEmpty
                              ? t('Máy này chưa tạo được khoá điện thoại')
                              : t('Khoá điện thoại {0}', [_fingerprint]),
                          style: TextStyle(
                            color: _fingerprint.isEmpty
                                ? DeckColors.danger
                                : DeckColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _connecting ? null : _connect,
                    child: _connecting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text(t('Ghép cặp')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _discoveryBlock() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: DeckColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DeckColors.line, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.wifi_tethering_rounded,
                  size: 16, color: DeckColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t('Máy tìm thấy trong mạng'),
                    style: TextStyle(color: DeckColors.muted, fontSize: 12)),
              ),
              InkWell(
                onTap: _scanning ? null : _scan,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: _scanning
                      ? SizedBox(
                          height: 13,
                          width: 13,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: DeckColors.muted),
                        )
                      : Text(t('Quét lại'),
                          style: TextStyle(
                              color: DeckColors.accent, fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_found.isEmpty)
            Text(
              t('Chưa thấy máy nào. Nhập IP thủ công ở dưới cũng được.'),
              style: TextStyle(color: DeckColors.muted, fontSize: 12),
            )
          else
            ..._found.map(
              (h) => InkWell(
                onTap: () => setState(() {
                  _host.text = h.ip;
                  _port.text = '${h.port}';
                }),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(
                    children: [
                      Icon(Icons.desktop_windows_rounded,
                          size: 16, color: DeckColors.live),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(h.name,
                            style: TextStyle(
                                color: DeckColors.text, fontSize: 13)),
                      ),
                      Text('${h.ip}:${h.port}',
                          style:
                              TextStyle(color: DeckColors.muted, fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
