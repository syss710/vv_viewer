/// 直连表单的**提交编排**：快照 → 归一化 → 回写 → 校验 → 取票 → 分流。
///
/// 为什么从 `pve_direct_page.dart` 拆出（G8：新文件 ≤250 行）：页面剩下的是
/// 「摆位 + 返回护栏 + 预填时序」，而提交是一条**五步顺序固定**的流水线。
/// 混在一起时，最容易出的错（在第 2 步之后又去读一次控制器，于是「校验的是
/// A、写回的是 B」）就藏在页面的一堆 `if` 里。独立出来之后，这条流水线的
/// 每一步都只碰同一份 [PveSubmitPlan]。
///
/// 本文件只 import domain 与本层的纯逻辑，**不认识路由**：导航由调用方按
/// [PveSubmitOutcome] 决定（成功要 `pushReplacement`，页面才知道往哪走）。
library;

import 'package:flutter/widgets.dart';

import '../../core/strings/error_text.dart';
import '../../domain/ports/pve_direct_gateway.dart';
import 'pve_direct_controller.dart';
import 'pve_form_handles.dart';

/// 一次提交的三种结局（页面据它决定「弹 toast / 报错 / 跳详情」）。
enum PveSubmitStage {
  /// 校验没过：字段已标红，页面负责首错获焦 + 提示。
  invalid,

  /// 网关成功：`connectionId` 是落库后的记录 id（合并时是旧 id）。
  success,

  /// 网关失败：`failedCode` 是 02-ux §6 的展示码，`error` 是渲染好的文案。
  failed,
}

/// 提交结果。[error] 只在 [PveSubmitStage.failed] 时非空。
class PveSubmitOutcome {
  const PveSubmitOutcome._(this.stage, {this.connectionId, this.error, this.username, this.host, this.port});

  const PveSubmitOutcome.invalid()
    : stage = PveSubmitStage.invalid,
      connectionId = null,
      error = null,
      username = null,
      host = null,
      port = null;

  final PveSubmitStage stage;
  final String? connectionId;
  final ErrorEntry? error;

  /// 失败时的输入快照（脱敏用途：错误文案里的「用户名/地址:端口」要用**原始
  /// 归一化值**，而不是回读控制器——回读会把用户在这期间的改动混进来）。
  final String? username;
  final String? host;
  final int? port;

  bool get isInvalid => stage == PveSubmitStage.invalid;
  bool get isSuccess => stage == PveSubmitStage.success;
  bool get isFailed => stage == PveSubmitStage.failed;
}

/// 执行一次提交。**不导航、不弹 toast**——那两件事由页面做（它才知道
/// `pushReplacement` 的目标与 toast 挂在哪个 Overlay 上）。
///
/// 顺序不可换（02-ux §4.2 + 03-frontend-plan §5.6）：
/// 1. 取快照 `planSubmit(handles.current)`；
/// 2. **立刻回写**归一化值：即使校验没过，地址栏里的
///    `https://h:8006/a/b` 也已经是 `h` + `8006`，用户看到的错因才和他
///    看到的字段对得上；
/// 3. 校验失败 → 直接返回，不进 loading；
/// 4. 进 loading（`handles.submitting = true`，页面据此禁用全部字段，TC-067）；
/// 5. 取票；失败**保留输入**（只清 loading，不动任何控制器，TC-068）。
Future<PveSubmitOutcome> runPveSubmit({
  required PveFormHandles handles,
  required PveDirectGateway gateway,
}) async {
  final plan = planSubmit(handles.current);
  handles.writeBack(plan.values);
  handles.errors = plan.errors;
  if (!plan.ok) return const PveSubmitOutcome.invalid();

  handles.submitting = true;
  final v = plan.values;
  final result = await gateway.fetchAndSave(
    PveDirectRequest(
      host: v.host,
      port: int.tryParse(v.port) ?? kDefaultPvePort,
      useTls: v.useTls,
      username: v.username,
      password: v.password,
      node: v.node,
      vmid: int.tryParse(v.vmid) ?? 0,
      proxyHost: v.proxy.isEmpty ? null : v.proxy,
    ),
  );

  if (result.success) {
    return PveSubmitOutcome._(
      PveSubmitStage.success,
      connectionId: result.connectionId,
    );
  }

  handles.submitting = false;
  final entry = ErrorText.of(
    result.failedCode ?? Code.generic,
    user: v.username,
    host: v.host,
    port: int.tryParse(v.port),
  );
  return PveSubmitOutcome._(
    PveSubmitStage.failed,
    error: entry,
    username: v.username,
    host: v.host,
    port: int.tryParse(v.port),
  );
}

/// 首错获焦并滚入视口（TC-064）。顺序即 02-ux §4.2 的焦点序。
///
/// 先 `requestFocus` 再 `ensureVisible`：反过来的话滚动用的是旧焦点位置的
/// 上下文，在长表单里会把用户带到相邻那一格。
void focusFirstPveError(
  PveFormHandles handles,
  Map<String, String> errors,
) {
  final order = <String, FocusNode>{
    'host': handles.hostFocus,
    'username': handles.usernameFocus,
    'password': handles.passwordFocus,
    'port': handles.portFocus,
    'tlsPort': handles.tlsPortFocus,
    'node': handles.nodeFocus,
    'vmid': handles.vmidFocus,
  };
  for (final entry in order.entries) {
    if (!errors.containsKey(entry.key)) continue;
    final node = entry.value;
    node.requestFocus();
    final ctx = node.context;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.15,
        duration: const Duration(milliseconds: 200),
      );
    }
    return;
  }
}