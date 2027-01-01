/// 「打开编辑弹层」的**唯一入口**：`edit_sheet.dart` 的宿主侧包装。
///
/// 为什么单独一个文件（G8：新文件 ≤250 行，而 `edit_sheet.dart` 是弹层本体，
/// 已经贴着上限）：弹层本体只关心「怎么画、怎么校验、怎么落库」；
/// 这里关心的是**打开它之后页面该看到什么**——一句「已保存」，以及调用方
/// 拿到保存后的 id 去做 D8 的定位高亮。两者改动理由不同。
///
/// 三个入口（详情页 ⋮「编辑」、连接库行 ⋮「编辑」、连接库 `+`「新增」）
/// **都走 [openEditSheet]**：三处各写一遍「拿到结果 → 弹 toast」迟早会漏一处，
/// 而「保存成功却没有任何反馈」在用户眼里就是「点了没生效」。
library;

import 'package:flutter/material.dart';

import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';
import '../../design_system/widgets/vv_toast.dart';
import '../../domain/models/connection.dart';
import 'edit_sheet.dart';

/// 打开弹层并处理保存后的反馈；返回**保存后的连接 id**（null = 用户取消）。
///
/// 调用方拿这个 id 做的事情各不相同：
/// - 连接库（`+` 新增 / 行 ⋮ 编辑）：按 id 定位并高亮 1.5s（D8）；
/// - 详情页 ⋮ 编辑：不需要——它按**同一个 id** 重算，
///   `connectionByIdProvider(id)` 自己会跟着列表流刷新。
///
/// [context] 是**页面**的 context（不是弹层的）：弹层已经先 `pop` 再返回，
/// 页面还在树上，toast 挂到根 Overlay 上不会随弹层一起消失。
Future<String?> openEditSheet(
  BuildContext context, {
  Connection? connection,
}) async {
  final savedId = await showEditSheet(context, connection: connection);
  if (savedId == null || !context.mounted) return savedId;
  VvToast.show(
    context,
    message: kToastSaved,
    kind: VvToastKind.success,
    keyValue: Keys.toastSaved,
  );
  return savedId;
}
