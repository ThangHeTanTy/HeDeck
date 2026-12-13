import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n.dart';
import '../models/deck.dart';
import '../models/templates.dart';
import '../services/deck_connection.dart';
import '../services/store.dart';
import '../services/tile_actions.dart';
import '../theme.dart';

const _sheetShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
);

Widget _title(String text, [String? sub]) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text,
              style: TextStyle(
                  color: DeckColors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600)),
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(sub,
                style: TextStyle(
                    color: DeckColors.muted, fontSize: 12, height: 1.4)),
          ],
        ],
      ),
    );

Future<bool> _confirm(BuildContext context, String title, String body,
    String ok) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: DeckColors.surface,
      title: Text(title, style: TextStyle(color: DeckColors.text, fontSize: 17)),
      content: Text(body,
          style: TextStyle(color: DeckColors.muted, fontSize: 13, height: 1.4)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false), child: Text(t('Huỷ'))),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

// ------------------------------------------------------------ bố cục mẫu

/// Chọn bố cục mẫu. [firstRun]: lần đầu mở app — thay luôn trang mẫu trống.
Future<void> showTemplateSheet(BuildContext context,
    {bool firstRun = false}) async {
  final store = context.read<Store>();
  final conn = context.read<DeckConnection>();
  if (firstRun) await store.setTemplateAsked();
  if (!context.mounted) return;

  final picked = await showModalBottomSheet<DeckTemplate>(
    context: context,
    backgroundColor: DeckColors.surface,
    isScrollControlled: true,
    shape: _sheetShape,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _title(
                  firstRun ? t('Bắt đầu nhanh với bố cục mẫu') : t('Bố cục mẫu'),
                  t('Dựng sẵn một trang theo việc bạn hay làm. App nào máy tính không có thì bỏ qua. Sửa lại thoải mái sau đó.')),
              for (final tpl in DeckTemplate.all)
                ListTile(
                  leading: Icon(tpl.icon, color: DeckColors.accent),
                  title: Text(tpl.name,
                      style: TextStyle(color: DeckColors.text, fontSize: 14)),
                  subtitle: Text(tpl.hint,
                      style: TextStyle(color: DeckColors.muted, fontSize: 11)),
                  onTap: () => Navigator.pop(ctx, tpl),
                ),
              if (firstRun)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(t('Để trống, tự dựng từ đầu')),
                  ),
                )
              else
                const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    ),
  );
  if (picked == null || !context.mounted) return;

  final pages = picked.build(appFinder(conn.catalog));
  final empty = pages.every((p) => p.tiles.every((x) => x.isEmpty));
  if (empty) {
    showDeckSnack(context, t('Mẫu này chưa có ô nào dùng được trên máy tính này'));
    return;
  }
  // Còn là trang mẫu trống thì thay luôn; đã có bố cục riêng thì thêm trang
  // mới vào cuối, không xoá gì của người dùng.
  final blank = store.pages.every((p) => p.tiles.every((x) => x.isEmpty));
  if (firstRun || blank) {
    await store.replacePages(pages);
  } else {
    await store.addPages(pages);
  }
  if (context.mounted) {
    showDeckSnack(context, t('Đã thêm bố cục "{0}"', [picked.name]));
  }
}

// ------------------------------------------------------- xuất / nhập

Future<void> showLayoutIoSheet(BuildContext context) async {
  final store = context.read<Store>();
  final conn = context.read<DeckConnection>();
  final pcOk = conn.isOnline && conn.hasNewTiles;

  Widget item(IconData icon, String label, String sub, String value,
          {bool enabled = true}) =>
      ListTile(
        enabled: enabled,
        leading: Icon(icon, size: 20, color: DeckColors.muted),
        title: Text(label,
            style: TextStyle(
                color: enabled ? DeckColors.text : DeckColors.muted,
                fontSize: 14)),
        subtitle: Text(sub,
            style: TextStyle(color: DeckColors.muted, fontSize: 11)),
        onTap: () => Navigator.pop(context, value),
      );

  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: DeckColors.surface,
    isScrollControlled: true,
    shape: _sheetShape,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title(t('Xuất / nhập bố cục'),
                t('Chia sẻ bố cục với bạn bè, hoặc cất một bản để dùng lại.')),
            item(Icons.save_alt_rounded, t('Lưu vào máy tính'),
                t('Tệp .hedeck trong thư mục Tài liệu\\HeDeck'), 'pcSave',
                enabled: pcOk),
            item(Icons.folder_open_rounded, t('Mở từ máy tính'),
                t('Chọn một tệp .hedeck đã lưu'), 'pcLoad',
                enabled: pcOk),
            Divider(height: 1, color: DeckColors.line),
            item(Icons.copy_rounded, t('Chép bố cục'),
                t('Dán vào tin nhắn để gửi cho người khác'), 'copy'),
            item(Icons.paste_rounded, t('Dán bố cục'),
                t('Dùng bố cục người khác gửi'), 'paste'),
            Divider(height: 1, color: DeckColors.line),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Text(
                t('Muốn sắp xếp bằng chuột? Trên máy tính, mở cửa sổ HeDeck → bấm "Sửa bố cục". Lưu xong điện thoại nhận ngay.'),
                style: TextStyle(
                    color: DeckColors.muted, fontSize: 12, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  final data = layoutExport(store.pages, store.rows);
  Future<void> apply(Object? raw) async {
    final parsed = layoutImport(raw);
    if (parsed == null) {
      showDeckSnack(context, t('Đây không phải bố cục HeDeck'));
      return;
    }
    final (pages, rows) = parsed;
    final ok = await _confirm(
        context,
        t('Thay bố cục hiện tại?'),
        t('Bố cục mới có {0} trang. Bố cục đang dùng sẽ bị thay (chép ra trước nếu muốn giữ).',
            [pages.length]),
        t('Thay'));
    if (!ok || !context.mounted) return;
    await store.replacePages(pages, rows: rows);
    if (context.mounted) showDeckSnack(context, t('Đã nhập bố cục'));
  }

  switch (choice) {
    case 'copy':
      await Clipboard.setData(ClipboardData(text: jsonEncode(data)));
      if (context.mounted) showDeckSnack(context, t('Đã chép bố cục'));
      break;
    case 'paste':
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      Object? raw;
      try {
        raw = jsonDecode(clip?.text ?? '');
      } catch (_) {}
      if (context.mounted) await apply(raw);
      break;
    case 'pcSave':
      final name = await _askText(context, t('Tên tệp'),
          store.hostName.isEmpty ? 'HeDeck' : 'HeDeck ${store.hostName}');
      if (name == null || name.trim().isEmpty) return;
      conn.layoutSave(name.trim(), data);
      break;
    case 'pcLoad':
      try {
        final files = await conn.layoutList();
        if (!context.mounted) return;
        if (files.isEmpty) {
          showDeckSnack(context, t('Chưa có tệp .hedeck nào trong Tài liệu\\HeDeck'),
              seconds: 3);
          return;
        }
        final file = await showModalBottomSheet<String>(
          context: context,
          backgroundColor: DeckColors.surface,
          isScrollControlled: true,
          shape: _sheetShape,
          builder: (ctx) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.8),
              child: ListView(
                shrinkWrap: true,
                children: [
                  _title(t('Mở bố cục từ máy tính')),
                  for (final f in files)
                    ListTile(
                      leading: Icon(Icons.description_rounded,
                          color: DeckColors.accent),
                      title: Text(f.name,
                          style:
                              TextStyle(color: DeckColors.text, fontSize: 14)),
                      subtitle: Text(
                          _date(DateTime.fromMillisecondsSinceEpoch(
                              f.time * 1000)),
                          style: TextStyle(
                              color: DeckColors.muted, fontSize: 11)),
                      onTap: () => Navigator.pop(ctx, f.file),
                    ),
                ],
              ),
            ),
          ),
        );
        if (file == null || !context.mounted) return;
        final loaded = await conn.layoutLoad(file);
        if (context.mounted) await apply(loaded);
      } catch (e) {
        if (context.mounted) {
          showDeckSnack(
              context, e.toString().replaceFirst(RegExp(r'^\w+Error: '), ''));
        }
      }
      break;
  }
}

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

Future<String?> _askText(BuildContext context, String title, String initial) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: DeckColors.surface,
      title: Text(title, style: TextStyle(color: DeckColors.text, fontSize: 17)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        style: TextStyle(color: DeckColors.text),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('Huỷ'))),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: Text(t('Lưu'))),
      ],
    ),
  );
}

// ------------------------------------------------------- nhiều máy tính

/// Bản Android dùng được với nhiều máy tính: mỗi máy một bố cục riêng.
/// Bản web do chính agent của một máy phục vụ nên không có mục này.
bool get canUseManyPcs => !kIsWeb;

Future<void> showPcSheet(BuildContext context) async {
  final store = context.read<Store>();
  final conn = context.read<DeckConnection>();

  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: DeckColors.surface,
    isScrollControlled: true,
    shape: _sheetShape,
    builder: (ctx) => SafeArea(
      child: StatefulBuilder(builder: (ctx, setSheet) {
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _title(t('Máy tính'),
                  t('Mỗi máy tính có bố cục riêng. Chạm để đổi máy.')),
              ListTile(
                leading: Icon(Icons.computer_rounded, color: DeckColors.live),
                title: Text(
                    store.hostName.isEmpty ? store.host : store.hostName,
                    style: TextStyle(color: DeckColors.text, fontSize: 14)),
                subtitle: Text(
                    t('Đang dùng · {0} trang', [store.pages.length]),
                    style: TextStyle(color: DeckColors.live, fontSize: 11)),
                trailing: Icon(Icons.check_rounded, color: DeckColors.live),
              ),
              for (final pc in store.otherPcs)
                ListTile(
                  leading:
                      Icon(Icons.computer_rounded, color: DeckColors.muted),
                  title: Text(pc.name.isEmpty ? t('máy tính') : pc.name,
                      style: TextStyle(color: DeckColors.text, fontSize: 14)),
                  subtitle: Text(t('{0} trang', [pc.pageCount]),
                      style: TextStyle(color: DeckColors.muted, fontSize: 11)),
                  trailing: IconButton(
                    tooltip: t('Bỏ máy này'),
                    icon: Icon(Icons.delete_outline_rounded,
                        size: 20, color: DeckColors.muted),
                    onPressed: () async {
                      final ok = await _confirm(
                          ctx,
                          t('Bỏ {0}?', [pc.name]),
                          t('Bố cục của máy này trên điện thoại sẽ mất. Muốn dùng lại phải ghép cặp lại.'),
                          t('Bỏ'));
                      if (!ok) return;
                      await store.removePc(pc.id);
                      setSheet(() {});
                    },
                  ),
                  onTap: () => Navigator.pop(ctx, 'go:${pc.id}'),
                ),
              Divider(height: 1, color: DeckColors.line),
              ListTile(
                leading: Icon(Icons.add_link_rounded, color: DeckColors.accent),
                title: Text(t('Ghép thêm máy tính'),
                    style: TextStyle(color: DeckColors.text, fontSize: 14)),
                subtitle: Text(t('Máy đang dùng vẫn được giữ, đổi lại lúc nào cũng được'),
                    style: TextStyle(color: DeckColors.muted, fontSize: 11)),
                onTap: () => Navigator.pop(ctx, 'add'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      }),
    ),
  );
  if (choice == null || !context.mounted) return;

  await conn.stop();
  conn.resetForNewPc();
  if (choice == 'add') {
    await store.addPc();
  } else if (choice.startsWith('go:')) {
    await store.switchPc(choice.substring(3));
  }
  // Màn hình deck tự dựng lại theo máy mới (SplashScreen theo profileId)
  // và tự kết nối.
}
