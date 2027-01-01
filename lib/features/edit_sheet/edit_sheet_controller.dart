/// 编辑弹层的**纯逻辑层**：初值、校验、脏判定、保存分流。
///
/// 与 `pve_direct_controller.dart` 同一套理由（G8 + 可测性）：弹层的 widget 用例
/// 要摆键盘、等动画，代价高；而「主机空 → `k_err_host_required`」「PVE 目标
/// 只读」这类规则是纯函数，毫秒级就能覆盖（TC-096 / TC-097 的一半分量）。
///
/// 纯 Dart，不 import Flutter：本文件的单测不需要 `WidgetTester`。
library;

import '../../core/strings/vv_strings.dart';
import '../../domain/models/connection.dart';
import '../../domain/services/host_normalizer.dart';

/// 弹层的一次编辑结果。
class EditDraft {
  const EditDraft({
    required this.title,
    required this.host,
    required this.port,
    required this.tlsPort,
    required this.proxy,
    this.hasSessionPassword = false,
  });

  final String title;
  final String host;
  final String port;
  final String tlsPort;
  final String proxy;
  final bool hasSessionPassword;

  /// 归一化后的草稿（host 走 `normalizeHost`：去 scheme / 尾斜杠 / 小写）。
  EditDraft normalized() => EditDraft(
    title: title.trim(),
    host: normalizeHost(host),
    port: port.trim(),
    tlsPort: tlsPort.trim(),
    proxy: normalizeHost(proxy),
    hasSessionPassword: hasSessionPassword,
  );

  List<String> get texts => [title, host, port, tlsPort, proxy];
}

/// 弹层**保存成功后**的返回值。
///
/// 为什么不返回 `bool`（PR4 的形态）：调用方要用它做两件事，缺一条都不行——
/// ① 弹「已保存」toast（成功信号本身）；② **定位高亮**（D8）那条记录，
/// 而这需要一个 id。新建时 id 由弹层自己生成（`Ulid.generate`），调用方
/// 在手外面根本不知道；只回一个 `true` 就只能「高亮失败」或「去列表里
/// 猜哪条是刚建的」——后者在同时存在同名记录时会猜错。
///
/// [isNew] 分开存而不是让调用方比 id：调用方手里的 `connection` 是
/// 「打开弹层时的入参」，新建时它是 null，但弹层关掉之后调用点常常已经
/// 不记得自己传了什么（尤其是同一个回调既服务新增又服务编辑）。
class EditSheetResult {
  const EditSheetResult({required this.id, required this.isNew});

  /// 落库记录的 id（新建时由弹层生成，编辑时与入参相同）。
  final String id;

  /// 是否新建。`true` 时调用方可以据此决定「高亮新行」这类只对新增有意义的反馈。
  final bool isNew;
}

/// 校验（02-ux §4.4：`k_err_host_required` / `k_err_need_port` / `k_err_port_range`）。
///
/// **PVE 来源不校验目标字段**：那五项在本弹层里是只读的（`k_hint_pve_readonly`），
/// 用户根本改不动，报一个「请填主机地址」只会让他去找一个不存在的输入框。
/// 只读 = 不校验，这条在 [validateDraft] 里由 [readonlyTarget] 表达。
Map<String, String> validateDraft(EditDraft draft, {required bool readonlyTarget}) {
  if (readonlyTarget) return const {};
  final d = draft.normalized();
  final errors = <String, String>{};
  if (d.host.isEmpty) errors['host'] = kErrHostRequired;
  final portEmpty = d.port.isEmpty;
  final tlsEmpty = d.tlsPort.isEmpty;
  if (portEmpty && tlsEmpty) {
    errors['port'] = kErrNeedPort;
  } else if (!portEmpty && !_validPort(d.port)) {
    errors['port'] = kErrPortRange;
  } else if (!tlsEmpty && !_validPort(d.tlsPort)) {
    errors['tlsPort'] = kErrPortRange;
  }
  return errors;
}

bool _validPort(String raw) {
  final n = int.tryParse(raw);
  return n != null && n >= 1 && n <= 65535;
}

/// 是否为「新增」（null 表示新增，不是编辑）。
bool isNewConnection(Connection? source) => source == null;

/// 弹层标题（02-ux §6 `k_title_new` / `k_title_edit`）。
String sheetTitleOf(Connection? source) =>
    isNewConnection(source) ? kTitleNew : kTitleEdit;

/// PVE 目标是否只读（02-ux §4.4：换地址或虚拟机会变成另一台机器）。
///
/// 判据是 `source == pve` **且**已有 `pve` 目标：迁移期可能存在
/// `source == pve` 但 `pve == null` 的旧记录，那种记录必须允许补齐地址。
bool readonlyTargetOf(Connection? source) =>
    source != null && source.pve != null;

/// 从记录取初值。null → 空草稿（新增）。
EditDraft draftOf(Connection? source) {
  if (source == null) return const EditDraft(title: '', host: '', port: '', tlsPort: '', proxy: '');
  final target = source.pve;
  if (target != null) {
    return EditDraft(
      title: source.title ?? '',
      host: target.host,
      port: '${target.port}',
      tlsPort: source.tlsPort == null ? '' : '${source.tlsPort}',
      proxy: source.proxy ?? '',
      hasSessionPassword: source.hasSessionPassword,
    );
  }
  return EditDraft(
    title: source.title ?? '',
    host: source.host ?? '',
    port: source.port == null ? '' : '${source.port}',
    tlsPort: source.tlsPort == null ? '' : '${source.tlsPort}',
    proxy: source.proxy ?? '',
    hasSessionPassword: source.hasSessionPassword,
  );
}

/// 把草稿合并回记录。
///
/// **PVE 目标字段一概不动**（只换 `title`）：记录是数据事故的边界，
/// 「编辑名称」不该顺手把 host 也重算一遍。非 PVE 记录才更新端点。
Connection applyDraft(Connection source, EditDraft draft) {
  final title = draft.title.trim();
  if (readonlyTargetOf(source)) {
    return source.copyWith(title: title.isEmpty ? null : title);
  }
  final d = draft.normalized();
  return source.copyWith(
    title: title.isEmpty ? null : title,
    host: d.host.isEmpty ? null : d.host,
    port: d.port.isEmpty ? null : int.tryParse(d.port),
    tlsPort: d.tlsPort.isEmpty ? null : int.tryParse(d.tlsPort),
    proxy: d.proxy.isEmpty ? null : d.proxy,
  );
}