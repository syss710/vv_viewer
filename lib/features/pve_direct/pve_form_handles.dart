/// 直连表单的**字段状态容器**：8 个控制器 + 7 个焦点节点 + 4 个开关 + 错误表。
///
/// 为什么从 `pve_direct_page.dart` 拆出（G8：新文件 ≤250 行）：这些成员都是
/// 「跟着字段走」的，生命周期只有 `dispose` 一处收尾；页面剩下的职责是
/// 提交编排与导航，那是完全不同的关注点。分开之后，页面不再有一段 40 行的
/// `@override get x => _x` 样板。
///
/// 本类**不持 `State`、不调 `setState`**：需要重建时调构造时注入的
/// [PveFormHandles.onDirty]（由页面绑到 `setState`）。这条约束让「哪些操作会
/// 触发重建」在页面里一眼可数，而不是散落在每个 setter 里。
library;

import 'package:flutter/material.dart';

import 'pve_direct_controller.dart';
import 'pve_prefill.dart';
import 'widgets/pve_direct_sections.dart';

class PveFormHandles implements PveDirectFormHost {
  PveFormHandles({required VoidCallback onDirty}) : _onDirty = onDirty;

  /// 字段变化时的重建回调（页面绑 `setState`）。
  final VoidCallback _onDirty;

  @override
  final TextEditingController host = TextEditingController();
  @override
  final TextEditingController port = TextEditingController();
  @override
  final TextEditingController tlsPort = TextEditingController();
  @override
  final TextEditingController username = TextEditingController();
  @override
  final TextEditingController password = TextEditingController();
  @override
  final TextEditingController node = TextEditingController();
  @override
  final TextEditingController vmid = TextEditingController();
  @override
  final TextEditingController proxy = TextEditingController();

  @override
  final FocusNode hostFocus = FocusNode();
  @override
  final FocusNode portFocus = FocusNode();
  @override
  final FocusNode tlsPortFocus = FocusNode();
  @override
  final FocusNode usernameFocus = FocusNode();
  @override
  final FocusNode passwordFocus = FocusNode();
  @override
  final FocusNode nodeFocus = FocusNode();
  @override
  final FocusNode vmidFocus = FocusNode();

  @override
  bool useTls = true;
  @override
  bool showPassword = false;
  @override
  bool advanced = false;

  /// 提交中：**全部**字段禁用（TC-067）。
  @override
  bool submitting = false;

  @override
  Map<String, String> errors = const {};

  /// 是否有未保存改动（决定返回时要不要走 `k_discard`）。
  ///
  /// 预填**不算**改动：用户什么都没碰就按返回，弹「丢弃已填内容？」是噪音。
  bool dirty = false;

  /// 预填提示文案；null = 不提示。
  @override
  String? hint;

  @override
  void markDirty() {
    if (dirty) return; // 只在 false→true 时重建一次
    dirty = true;
    _onDirty();
  }

  @override
  void toggleTls(bool value) {
    useTls = value;
    dirty = true;
    _onDirty();
  }

  @override
  void togglePassword() {
    // 掩码切换**不是**内容改动，不置 dirty。
    showPassword = !showPassword;
    _onDirty();
  }

  @override
  void toggleAdvanced() {
    advanced = !advanced;
    _onDirty();
  }

  /// 当前值快照（提交入口）。
  PveFormValues get current => PveFormValues(
    host: host.text,
    port: port.text,
    tlsPort: tlsPort.text,
    useTls: useTls,
    username: username.text,
    password: password.text,
    node: node.text,
    vmid: vmid.text,
    proxy: proxy.text,
  );

  /// 把归一化结果写回控制器。**只写有变化的**：无条件赋值会让光标回到行首。
  void writeBack(PveFormValues v) {
    void put(TextEditingController c, String next) {
      if (c.text != next) c.text = next;
    }

    put(host, v.host);
    put(port, v.port);
    put(tlsPort, v.tlsPort);
    put(username, v.username);
    put(node, v.node);
    put(vmid, v.vmid);
    put(proxy, v.proxy);
  }

  /// 应用预填并在**首帧之后**请求焦点。
  ///
  /// 必须等一帧：`Field` 里的 `TextField` 到那个时刻才把焦点节点挂到树上，
  /// 提前 `requestFocus` 会静默失败（表现为「焦点不在密码框」）。
  void applyPrefill(PvePrefill p) {
    final v = p.values;
    host.text = v.host;
    port.text = v.port;
    username.text = v.username;
    node.text = v.node;
    vmid.text = v.vmid;
    useTls = v.useTls;
    hint = p.hint;
    dirty = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      (p.focusPassword ? passwordFocus : hostFocus).requestFocus();
    });
  }

  /// 释放全部控制器与焦点节点。
  void dispose() {
    for (final c in [host, port, tlsPort, username, password, node, vmid, proxy]) {
      c.dispose();
    }
    for (final f in [
      hostFocus,
      portFocus,
      tlsPortFocus,
      usernameFocus,
      passwordFocus,
      nodeFocus,
      vmidFocus,
    ]) {
      f.dispose();
    }
  }
}