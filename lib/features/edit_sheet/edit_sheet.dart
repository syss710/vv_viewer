/// 新增 / 编辑连接弹层（02-ux §4.4 + 03-frontend-plan §5.1）。
///
/// 本文件是**弹层外壳**：高度与键盘偏移、头部（取消 / 标题 / 保存）、脏状态下的
/// 丢弃确认、写库与失败处置。字段摆位在 `edit_sheet_fields.dart`，
/// 校验与草稿规则在 `edit_sheet_controller.dart`。
///
/// 四条硬约束：
/// - **全高**：`isScrollControlled: true` + 高度 = `屏高 - 状态栏 - 键盘`；
/// - **保存固定顶部右侧**：不随内容滚动、不被键盘顶走（A6 / TC-100）；
/// - PVE 目标五项**只读** + `k_hint_pve_readonly`，只允许改名称（TC-097）；
/// - 写库失败 `k_err_save` 且**不关弹层**、不清输入（TC-099）。
library;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../domain/models/connection.dart';
import '../../domain/models/connection_type.dart';
import '../../domain/services/ulid.dart';
import '../../providers.dart';
import 'edit_sheet_chrome.dart';
import 'edit_sheet_controller.dart';
import 'edit_sheet_fields.dart';

/// 打开编辑弹层。[connection] 为 null 表示新增。
///
/// 返回**保存后的连接 id**（新增时是新生成的 ULID），null = 取消。
/// 返回 id 而不是 `true`：调用方拿到 id 才能做 D8 的「保存后定位并高亮
/// 1.5s」——新增出来的那条 id 只有弹层自己知道。
Future<String?> showEditSheet(
  BuildContext context, {
  Connection? connection,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    // 必须走根导航器：弹层里还会弹「丢弃确认」对话框，子导航器会让关闭迷路。
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: VVElevation.scrim,
    // 下拉关闭由内部拦（有改动要走 k_discard），不让系统直接拖走。
    enableDrag: false,
    builder: (_) => EditSheet(connection: connection),
  );
}

class EditSheet extends ConsumerStatefulWidget {
  const EditSheet({super.key, this.connection});

  final Connection? connection;

  @override
  ConsumerState<EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends ConsumerState<EditSheet> {
  late final EditDraft _initial = draftOf(widget.connection);
  late final _title = TextEditingController(text: _initial.title);
  late final _host = TextEditingController(text: _initial.host);
  late final _port = TextEditingController(text: _initial.port);
  late final _tlsPort = TextEditingController(text: _initial.tlsPort);
  late final _proxy = TextEditingController(text: _initial.proxy);

  bool _dirty = false;
  bool _saving = false;
  Map<String, String> _errors = const {};
  String? _saveError;

  bool get _readonly => readonlyTargetOf(widget.connection);

  @override
  void dispose() {
    for (final c in [_title, _host, _port, _tlsPort, _proxy]) {
      c.dispose();
    }
    super.dispose();
  }

  void _markDirty() {
    if (_dirty) return;
    setState(() => _dirty = true);
  }

  EditDraft get _draft => EditDraft(
    title: _title.text,
    host: _host.text,
    port: _port.text,
    tlsPort: _tlsPort.text,
    proxy: _proxy.text,
  );

  Future<void> _save() async {
    final errors = validateDraft(_draft, readonlyTarget: _readonly);
    setState(() {
      _errors = errors;
      _saveError = null;
    });
    if (errors.isNotEmpty) return;

    setState(() => _saving = true);
    final repo = ref.read(connectionRepositoryProvider);
    final now = ref.read(clockProvider).now();
    try {
      final source = widget.connection;
      // 保存后的 id：新增走新生成的 ULID，编辑**仍是同一个 id**（走 replace，
      // 不新建一条——TC-097 的后半句）。
      final String savedId;
      if (source == null) {
        final created = _newConnection(_draft.normalized(), now);
        await repo.upsert(created);
        savedId = created.id;
      } else {
        await repo.replace(source.id, applyDraft(source, _draft));
        savedId = source.id;
      }
      if (!mounted) return;
      Navigator.of(context).pop(savedId);
    } catch (_) {
      // 写库失败：**不关弹层、不清输入**。用户改个名字就能重试，
      // 关掉弹层等于让他把刚填的东西再敲一遍。
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = kErrSave;
      });
    }
  }

  /// 新增：一张手填记录。id 走 `Ulid.generate(time:)`——**不用**
  /// `DateTime.now()`（G11），时间一律来自注入的 `clockProvider`。
  static Connection _newConnection(EditDraft d, DateTime now) => Connection(
    id: Ulid.generate(time: now),
    source: ConnectionSource.manual,
    type: ConnectionType.spice,
    title: d.title.isEmpty ? null : d.title,
    host: d.host.isEmpty ? null : d.host,
    port: int.tryParse(d.port),
    tlsPort: int.tryParse(d.tlsPort),
    proxy: d.proxy.isEmpty ? null : d.proxy,
    createdAt: now,
  );

  /// 有改动才拦（取消 / 返回 / 遮罩，TC-098）。
  Future<bool> _confirmClose() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey<String>(Keys.discardDialog),
        content: const Text(kDiscard),
        actions: [
          TextButton(
            key: const ValueKey<String>(Keys.discardCancel),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(kCancel),
          ),
          TextButton(
            key: const ValueKey<String>(Keys.discardConfirm),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('丢弃'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _requestClose() async {
    if (_saving) return;
    if (await _confirmClose() && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final geo = EditSheetGeometry.of(context);

    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: Padding(
        padding: EdgeInsets.only(top: geo.topGap, bottom: geo.viewInsets),
        child: SizedBox(
          height: geo.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(VVRadius.sheet),
              ),
            ),
            child: Column(
              key: const ValueKey<String>(Keys.sheetEdit),
              children: [
                sheetHandle(scheme),
                sheetHeaderBar(
                  scheme,
                  title: sheetTitleOf(widget.connection),
                  onCancel: _saving ? null : _requestClose,
                  onSave: _saving ? null : _save,
                  saving: _saving,
                ),
                Expanded(
                  child: EditSheetFields(
                    controllers: EditFieldControllers(
                      title: _title,
                      host: _host,
                      port: _port,
                      tlsPort: _tlsPort,
                      proxy: _proxy,
                    ),
                    errors: _errors,
                    enabled: !_saving,
                    readonlyTarget: _readonly,
                    bottomInset: geo.bottomInset,
                    onChanged: _markDirty,
                    saveError: _saveError,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
