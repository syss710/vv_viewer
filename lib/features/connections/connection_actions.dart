/// 连接库的**动作层**：点圆钮直接连、`+` 新增、打开 `.vv`。
///
/// 为什么单独一个文件：这三件事都要碰路由与提示，而页面只该管「摆哪、
/// 什么时候弹」。放在一起还带来一个硬性好处——**`repo.touch` 的唯一调用点
/// 不在本文件、也不在首页任何地方**（它属于 `session_handoff` 拿到
/// `success == true` 之后），grep 一次就能确认浏览不会改排序（P1-2 / TC-081）。
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../app/deep_link.dart';
import '../../app/routes.dart';
import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';
import '../../design_system/widgets/vv_toast.dart';
import '../../domain/models/connection.dart';
import '../../domain/ports/vv_file_source.dart';
import '../../providers.dart';
import '../connection_detail/detail_actions.dart';
import '../edit_sheet/edit_sheet_open.dart';

/// 首页可触发的动作集合。
///
/// 无状态、不吃 `ref`：**不在这里启动会话、不读仓库**。首页的点击只有
/// 两种结果——导航，或一句「还没做」的提示。把所有副作用留在详情页与
/// `session_handoff`，是 A1（总 tap=1、`launchCount`=1）能成立的前提：
/// 首页若抢先 `launchSession`，同一次点击就会启动两次。
abstract final class ConnectionActions {
  /// 点圆钮：进详情并请求自动启动（`autostart=true`，02-ux D2）。
  ///
  /// 启动时机的唯一权威是详情页的首帧双守卫；本方法只 push 一次。
  ///
  /// **不调 `repo.touch`**：浏览、进详情、点行都不改排序（P1-2）。
  static void connect(BuildContext context, Connection c) {
    if (!context.mounted) return;
    context.push(Routes.detail(c.id, autostart: true));
  }

  /// 点行主体：进详情，**不自动启动**（`autostart=false`）。
  static void open(BuildContext context, Connection c) {
    if (!context.mounted) return;
    context.push(Routes.detail(c.id));
  }

  /// `+`：手动新增弹层（`edit_sheet` 的**新增**形态，无连接传入）。
  ///
  /// 返回保存后的新连接 id（取消 = null）。返回值不是给提示用的——toast 已在
  /// [openEditSheet] 里弹过；页面拿 id 做 D8 的「保存后定位并高亮 1.5s」，
  /// 而那条新记录的 id 只有弹层知道。
  static Future<String?> addManual(BuildContext context) =>
      openEditSheet(context);

  /// 行尾 ⋮「编辑」：同一个 `edit_sheet`，带上被编辑的连接（**同 id 保存**）。
  static Future<String?> edit(BuildContext context, Connection c) =>
      openEditSheet(context, connection: c);

  /// 「打开 .vv」：选文件 → 交给深链解析 → 落详情。
  ///
  /// 首页**不自己解析** `.vv`：解析失败要留在 `/` 并给 `k_err_vv_parse`，
  /// 而这套「解析 → 定位 → 错误映射」正是 `lib/app/deep_link.dart` 的职责；
  /// 在这里复制一份就会出现两条规则不同步的解析路径。
  ///
  /// [ref] 只为拿两个 provider：`vvFileSourceProvider`（选文件，接口在
  /// domain，实现注入）与 `deepLinkResolverProvider`。本文件属
  /// `lib/features/`，**不能 import `data/`**（G7 / L1）。
  ///
  /// 三种结果的处置：
  /// - 取消选择 → **静默返回**（正常路径，不是错误）；
  /// - 选到文件 → [openDeepLink] 内部 `push`，这里不重复导航；
  /// - 解析失败 → 留在库页 + 一条提示。提示走 `ScaffoldMessenger` 而不是
  ///   `VvToast`：`openDeepLink` 已在深链层统一了「失败不导航」，这里只
  ///   负责把话说到。
  static Future<void> openVv(BuildContext context, WidgetRef ref) async {
    final Uri? uri;
    try {
      uri = await ref.read(vvFileSourceProvider).pickVvFile();
    } on VvSourceUnavailableException catch (e) {
      if (context.mounted) _show(context, '打不开文件选择器（${e.code}）');
      return;
    }
    // 用户取消：什么都不做，不弹错。
    if (uri == null) return;
    if (!context.mounted) return;

    final resolver = ref.read(deepLinkResolverProvider);
    final result = await openDeepLink(context, resolver, uri);
    if (!context.mounted) return;
    final message = deepLinkFailureMessage(result, resolver);
    if (message != null) _show(context, message);
  }

  /// 行尾 ⋮ 的删除（PR4 W5.4：首页行 ⋮ 接删除）。
  ///
  /// 复用详情页那份确认弹层与仓库口（[deleteConnection] 是同一个实现）：
  /// 两处各自写一遍「清不清密码」的判断，迟早会有一边忘掉
  /// `deleteCredentials`，留下无人认领的凭据（TC-101）。
  ///
  /// **不 `go`**：本页就是连接库，删完留在原地即可；列表由
  /// `connectionsProvider` 的下一帧自己刷新，多一次路由跳转只会闪一下。
  static Future<void> delete(
    BuildContext context,
    WidgetRef ref,
    Connection c,
  ) async {
    final deleted = await deleteConnection(context, ref, c);
    if (!deleted || !context.mounted) return;
    VvToast.show(
      context,
      message: kToastDeleted,
      kind: VvToastKind.success,
      keyValue: Keys.toastDeleted,
    );
  }

  /// 一句提示。吞掉「不在树上」的情况：用户可能已经离开本页。
  static void _show(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}