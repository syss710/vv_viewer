/// 直连表单的**返回护栏**：有改动才二次确认，没改动直接走。
///
/// 为什么从 `pve_direct_page.dart` 拆出（G8：新文件 ≤250 行）：页面剩下的
/// 职责是「提交编排 + 字段摆位」，而「用户想走」是一条**独立的路径**——
/// 它由 AppBar 返回键与系统返回手势两个入口触发，与提交成败无关。
/// 混在页面里时，两处调用点各自抄一遍判断是很容易发生的事。
///
/// 判据只有一条（TC-070）：[dirty] 为 false 时**不弹**确认框。预填不算改动，
/// 用户什么都没碰就按返回，弹「丢弃已填内容？」是纯噪音。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';

/// 请求关闭本页。[dirty] 为 true 时先弹 [Keys.discardDialog] 二次确认。
///
/// 返回值表示「是否真的离开了」：确认丢弃或本来就没改动时为 true，
/// 用户点取消时为 false。调用点通常不关心，但返回值让「点取消后保留输入」
/// 这条（TC-070 的后半段）可以被独立验证。
Future<bool> requestPveClose(
  BuildContext context, {
  required bool dirty,
}) async {
  if (!dirty) {
    _close(context);
    return true;
  }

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
  if (discard != true) return false;
  if (!context.mounted) return false;
  _close(context);
  return true;
}

/// 能退就退，退不了回连接库。
///
/// 两种落点都要有：从库页 `push` 进来时栈里有上一页（退回去才符合预期）；
/// 而 `/pve` 也可能是冷启的**首屏**（深链 `DeepLinkSpicePlus`），此时
/// `canPop()` 为 false，`pop()` 会抛，只能 `go` 到库页。
void _close(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(Routes.library);
  }
}