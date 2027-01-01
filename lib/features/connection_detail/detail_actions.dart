/// 详情页的**动作层**：⋮ 菜单的三个动作、5 态主按钮的分流、返回。
///
/// 为什么单独一个文件：这些动作都要碰 `ref`（写库、导航、弹层），而页面
/// 只该管「摆哪、什么时候弹」。放在一起还带来一个可核查的性质——
/// **本文件不调 `repo.touch`**：`lastUsedAt` 的唯一写入点是
/// `session_handoff.dart` 拿到 `success == true` 之后（P1-2 / TC-031）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';
import '../../design_system/widgets/delete_confirm_sheet.dart';
import '../../design_system/widgets/vv_toast.dart';
import '../../domain/models/connection.dart';
import '../../providers.dart';
import '../edit_sheet/edit_sheet_open.dart';
import '../session/session_controller.dart';
import 'detail_controller.dart';
import 'widgets/detail_menu.dart';

/// 详情页可触发的动作集合。
abstract final class DetailActions {
  /// 主按钮点击的分流（02-ux §5「详情按钮」列）。
  ///
  /// 本 PR 里 5 态中有 **3 态能真做事**：
  /// - [DetailAction.connect] / [DetailAction.refetchConnect] / [DetailAction.retry]
  ///   → 发起一次会话启动（PR3 无取票，直接 launch；PR4 在这里插
  ///   `ensureFresh`）；
  /// - [DetailAction.loginConnect] / [DetailAction.reloginConnect]
  ///   → 回 `/pve?from=`（需要用户填密码/重新登录，本 PR 该页仍是旧页）。
  ///
  /// **不 push 新页面**（A4 的 `push=0`）：启动期由 `sessionController` 的
  /// `launching` 复用主按钮 loading。
  static Future<void> primary(
    BuildContext context,
    WidgetRef ref,
    Connection connection,
    DetailAction action,
  ) async {
    switch (action) {
      case DetailAction.connect:
      case DetailAction.refetchConnect:
      case DetailAction.retry:
        // 错误条先清掉：上次的失败不该和新一次尝试同时挂在屏幕上
        // （02-ux §6「同屏仅 1 条错误条」）。
        final session = ref.read(sessionControllerProvider.notifier);
        session.clearError();
        await session.start(connection);
      case DetailAction.loginConnect:
      case DetailAction.reloginConnect:
        if (!context.mounted) return;
        context.push(Routes.pveDirect(from: connection.id));
    }
  }

  /// ⋮ 菜单分流。
  static Future<void> menu(
    BuildContext context,
    WidgetRef ref,
    Connection connection,
    DetailMenuAction action,
  ) async {
    switch (action) {
      case DetailMenuAction.edit:
        // 与库页行 ⋮「编辑」、库页 `+` 是**同一个弹层、同一份保存逻辑**
        // （`edit_sheet.dart`）。保存成功后本页不需要手动刷新：
        // `connectionByIdProvider(id)` 走 `connectionsProvider` 那条流，
        // `repo.replace` 之后新值一到，本页按**同一个 id** 自己重算
        // （详情页不做 D8 的定位高亮——那是列表行的动效，本页没有行）。
        await openEditSheet(context, connection: connection);
      case DetailMenuAction.copy:
        await copyAll(context, connection);
      case DetailMenuAction.delete:
        await delete(context, ref, connection);
    }
  }

  /// 复制连接信息（**不含密码**，TC-090）。
  ///
  /// 文本拼装在 [DetailMenu.copyText] 里，那里只遍历信息面板的行——
  /// 那张表没有密码行，所以「不含密码」是结构保证而非自觉。
  static Future<void> copyAll(
    BuildContext context,
    Connection connection,
  ) async {
    await Clipboard.setData(ClipboardData(text: DetailMenu.copyText(connection)));
    if (!context.mounted) return;
    VvToast.show(context, message: '已复制连接信息', kind: VvToastKind.success);
  }

  /// 删除（D8：不可撤销，确认弹层默认勾选清密码）。
  ///
  /// 删除后**回连接库**：详情页正在显示一条已不存在的记录，留下来只会
  /// 让路由守卫在下次重建时把它踢走（出现一帧「这条连接已不存在」）。
  static Future<void> delete(
    BuildContext context,
    WidgetRef ref,
    Connection connection,
  ) async {
    final deleted = await deleteConnection(context, ref, connection);
    if (!deleted || !context.mounted) return;
    // toast 必须在 `go` **之前**弹：`go` 之后本页的 context 会随路由替换
    // 而下线，Overlay 取不到根节点时这条提示会被静默丢弃（TC-102 要它可见）。
    VvToast.show(
      context,
      message: kToastDeleted,
      kind: VvToastKind.success,
      keyValue: Keys.toastDeleted,
    );
    context.go(Routes.library);
  }
}

/// 删除确认 + 落库（**首页 ⋮ 与详情页 ⋮ 共用的唯一实现**）。
///
/// 返回是否真的删了（用户点取消 / 点遮罩关闭时为 false）。
///
/// 为什么抽成函数：这条链上有一处极易漏的参数——`deleteCredentials` 必须
/// 原样传下去（GAP-1 / TC-101）。两处各写一遍时，改了一边忘另一边是迟早的事，
/// 而「忘了传 false」只会表现为「密码莫名其妙还在」，没有任何报错。
Future<bool> deleteConnection(
  BuildContext context,
  WidgetRef ref,
  Connection connection,
) async {
  final result = await DeleteConfirmSheet.show(
    context,
    title: kDelTitle,
    message: kDelBody,
    confirmLabel: kDelConfirm,
    cancelLabel: kCancel,
    // 默认勾选（`DeleteConfirmSheet.purgeOptionDefault` 的默认值即 true）：
    // 删连接却不删密码会留下一组无人认领的凭据（TC-101）。
    purgeOptionLabel: kDelCheckbox,
  );
  if (result == null || !result.confirmed) return false;

  await ref
      .read(connectionRepositoryProvider)
      .delete(connection.id, deleteCredentials: result.purgeCredential);
  return true;
}

/// 「信息面板」的一行复制动作（行尾复制钮，48dp 热区）。
///
/// 与 [DetailActions.copyAll] 分开：那个复制整块，这个只复制一个值；
/// 两者的文案不同（toast 说的是「已复制」而不是「已复制连接信息」）。
Future<void> copyField(BuildContext context, String value) async {
  await Clipboard.setData(ClipboardData(text: value));
  if (!context.mounted) return;
  VvToast.show(context, message: '已复制', kind: VvToastKind.success);
}

/// 供 [Keys] 断言用：详情页主按钮的 key 集合（测试与页面共用）。
///
/// 放在这里而不是页面里：`detail_page.dart` 会 import 它，测试也 import 它，
/// 于是「5 态」这件事只有一个列表。
const List<String> kDetailPrimaryKeys = [
  Keys.btnConnect,
  Keys.btnLoginConnect,
  Keys.btnRefetchConnect,
  Keys.btnRetry,
  Keys.btnReloginConnect,
];