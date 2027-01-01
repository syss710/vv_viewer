/// 从 PVE 直连（`/pve`），02-ux §4.2 的实现。
///
/// 本文件只做**提交编排与导航**：快照 → 归一化 → 回写 → 校验 → 取票 → 分流，
/// 外加返回时的丢弃确认。字段状态在 `pve_form_handles.dart`，摆位在
/// `widgets/pve_direct_sections.dart`，纯规则在 `pve_direct_controller.dart`。
///
/// 三条容易写错的约束：
/// 1. **归一化在提交时做并回写**（不在 `onChanged` 里做）：边输边改会把
///    用户刚敲的 `https://` 前缀当场吃掉，光标乱跳（03-frontend-plan §5.6）；
/// 2. **校验只在提交时**：挂载时所有字段 `errorText == null`（TC-063）；
/// 3. **最近主机区恒不渲染**（TC-072 / D4）：本页不 import
///    `pve_host_card.dart`，那条回归因此是结构性的，不靠自觉。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../app/routes.dart';
import '../../core/strings/error_text.dart';
import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';
import '../../design_system/widgets/vv_toast.dart';
import '../../domain/models/pve_target.dart';
import '../../providers.dart';
import 'pve_direct_providers.dart';
import 'pve_close_guard.dart';
import 'pve_direct_submit.dart';
import 'pve_form_handles.dart';
import 'pve_prefill.dart';
import 'widgets/pve_direct_body.dart';

class PveDirectPage extends ConsumerStatefulWidget {
  const PveDirectPage({super.key, this.fromId});

  /// `?from=<id>`：用它预填（元数据齐全时焦点落密码）。
  final String? fromId;

  @override
  ConsumerState<PveDirectPage> createState() => _PveDirectPageState();
}

class _PveDirectPageState extends ConsumerState<PveDirectPage> {
  late final PveFormHandles _f = PveFormHandles(onDirty: _rebuild);
  ErrorEntry? _error;

  /// 还没找到 `?from=<id>` 指向的记录（null = 无事可做或已预填过）。
  ///
  /// 预填**不能**在首帧后的第一帧里一次定终身：`connectionsProvider` 是
  /// `StreamProvider`，它的首值来自 `watchConnections()`——一个真实的订阅，
  /// 必然晚于 `initState` 之后的那个 postFrame 回调。实测（本文件注释所对应
  /// 的 TC-065/066 复现）：首帧后读到的仍是 `AsyncLoading`，于是页面拿
  /// 「source == null」预填成一张**空表单**并从此不再尝试，用户的地址/节点/
  /// VMID 全部消失，点「获取票据并连接」直接报「请填主机地址」。
  ///
  /// 修法是把「等数据」显式化：先按 [PvePrefill] 的空语义占位（焦点落地址），
  /// 等记录真到了再补一次预填。见 [build] 里的 [ref.listen]。
  String? _pendingFrom;

  void _rebuild() {
    if (mounted) setState(() {});
  }

  /// 「[PvePrefill.focusPassword] 为 false 的那次占位已经做过了」。
  ///
  /// 占位只该发生一次：`connectionsProvider` 在 loading 期间可能推多帧，
  /// 每帧都重新请求一次焦点会把用户刚点进别的框的焦点抢回来。
  bool _placeheld = false;

  @override
  void initState() {
    super.initState();
    final from = widget.fromId;
    if (from == null || from.isEmpty) return;
    _pendingFrom = from;
    // 首帧之后**先按「还没拿到记录」预填一次**：焦点必须立刻落地址框，
    // 不能让用户在数据到达前面对一个焦点在虚空的表单。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingFrom == null) return;
      _tryPrefill();
    });
  }

  /// 记录到了就预填并清掉待办；还没到就返回，等下一次 `connectionsProvider`
  /// 变值（[build] 里的 [ref.listen] 会在那时再调一次）。
  void _tryPrefill() {
    final from = _pendingFrom;
    if (from == null) return;

    final target = _lookup(from);
    if (target == null && ref.read(connectionsProvider).isLoading) {
      if (!_placeheld) {
        _placeheld = true;
        _apply(prefillFrom(null));
      }
      return;
    }

    // 数据已就绪：id 不存在也到此为止（[prefillFrom] 的 null 分支就是
    // 「一张空表单 + 焦点落地址」，不弹错——用户本来就想新建一条）。
    _pendingFrom = null;
    _apply(prefillFrom(target == null ? null : _sourceOf(target)));
  }

  /// 从 `?from=` 的 id 取出 PVE 元数据。
  ///
  /// **直接读那帧列表、不走 `connectionByIdProvider`**：那个 family provider
  /// 自己 `watch(connectionsProvider)`，在这里 `read` 它只会拿到**上一次
  /// 订阅时**算出来的值——首次调用时是 `null`，之后就一直是 `null`
  /// （实测：列表已经是 `AsyncData` 了，读到的仍然是 null，于是预填两次
  /// 都按「没找到」走，表单恒空）。列表本身就在手边，直接查是唯一稳的写法。
  PveTarget? _lookup(String id) {
    final list = ref.read(connectionsProvider).valueOrNull;
    if (list == null) return null;
    for (final c in list) {
      if (c.id == id) return c.pve;
    }
    return null;
  }

  void _apply(PvePrefill p) {
    _f.applyPrefill(p);
    if (mounted) setState(() {});
  }

  static PveSource _sourceOf(PveTarget t) => PveSource(
    host: t.host,
    port: t.port,
    useTls: t.useTls,
    username: t.username,
    node: t.node,
    vmid: t.vmid,
  );

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  /// 提交：流水线在 `pve_direct_submit.dart`（G8 拆出），本方法只做三件
  /// 页面才有权做的事——失败时弹提示、成功后跳详情、401 时把焦点送回密码。
  Future<void> _submit() async {
    final outcome = await runPveSubmit(
      handles: _f,
      gateway: ref.read(pveDirectGatewayProvider),
    );
    if (!mounted) return;

    switch (outcome.stage) {
      case PveSubmitStage.invalid:
        focusFirstPveError(_f, _f.errors);
        setState(() => _error = null);
        VvToast.show(context, message: kToastFixFields);
      case PveSubmitStage.success:
        // 成功用 **pushReplacement**：否则返回键会退回一张已提交的表单，
        // 用户很容易再点一次「获取票据并连接」（TC-069）。
        context.pushReplacement(
          Routes.detail(outcome.connectionId!, autostart: true),
        );
      case PveSubmitStage.failed:
        setState(() => _error = outcome.error);
        // 认证失败把焦点送回密码框（02-ux §4.2）；其余错误不动焦点——
        // 用户的下一步可能是改端口或改地址。
        if (outcome.error?.code == Code.login401) {
          _f.passwordFocus.requestFocus();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 记录晚到的那一帧：`?from=` 的预填在这里补上（见 [_pendingFrom]）。
    ref.listen(connectionsProvider, (_, _) {
      if (_pendingFrom != null) _tryPrefill();
    });

    return PopScope(
      canPop: !_f.dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) requestPveClose(context, dirty: _f.dirty);
      },
      child: Scaffold(
        key: const ValueKey<String>(Keys.pagePveDirect),
        appBar: AppBar(
          leading: IconButton(
            key: const ValueKey<String>(Keys.btnBack),
            icon: const Icon(Icons.arrow_back),
            tooltip: '返回',
            onPressed: () => requestPveClose(context, dirty: _f.dirty),
          ),
          title: const Text('从 PVE 直连'),
        ),
        body: pveDirectBody(
          host: _f,
          error: _error?.message,
          onSubmit: _submit,
        ),
      ),
    );
  }
}
