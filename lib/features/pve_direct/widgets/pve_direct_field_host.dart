/// 直连表单的**字段宿主接口**（排版层与状态层之间的唯一契约）。
///
/// 为什么单独一个文件（G8：新文件 ≤250 行）：`pve_direct_sections.dart`
/// 只该回答「哪个字段摆在哪」；这个抽象类回答的是「页面必须提供什么」。
/// 两者的读者不同——加一个字段是实现者改接口 + 排版层加一个 `Field`，
/// 而拆分/重排分组只动排版层。合在一起时，`pve_direct_sections.dart`
/// 有一半行数是这 30 行声明，真正被改的分组代码反而被压到文件末尾。
///
/// 用窄接口而不是把 8 个控制器逐个当参数列一遍：参数列表一长，调用点就
/// 没人看得懂哪个是 host、哪个是 tlsPort（两者都是
/// `TextEditingController`，顺序写反不报错）。
library;

import 'package:flutter/material.dart';

/// 表单宿主：状态与回调都在 `PveFormHandles` 里，本接口只读它、调它。
abstract class PveDirectFormHost {
  TextEditingController get host;
  TextEditingController get port;
  TextEditingController get tlsPort;
  TextEditingController get username;
  TextEditingController get password;
  TextEditingController get node;
  TextEditingController get vmid;
  TextEditingController get proxy;

  FocusNode get hostFocus;
  FocusNode get portFocus;
  FocusNode get tlsPortFocus;
  FocusNode get usernameFocus;
  FocusNode get passwordFocus;
  FocusNode get nodeFocus;
  FocusNode get vmidFocus;

  /// 提交中：**全部**字段禁用（TC-067）。
  bool get submitting;

  bool get useTls;
  bool get showPassword;
  bool get advanced;

  /// 预填提示文案（`k_hint_prefilled` / `k_hint_prefill_host`）；null = 不提示。
  String? get hint;

  /// 字段名 → 错误文案。空 map = 无错（挂载时全空，TC-063）。
  Map<String, String> get errors;

  void markDirty();
  void toggleTls(bool value);
  void togglePassword();
  void toggleAdvanced();
}