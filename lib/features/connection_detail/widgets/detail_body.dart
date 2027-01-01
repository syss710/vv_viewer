/// 详情页的**主体**：头部 + 票据卡 + 信息面板 + 密码行 + 提示 + 错误条 + 主按钮。
///
/// 为什么从 `detail_page.dart` 拆出来（G8：新文件 ≤250 行）：页面文件剩下的
/// 职责是「三态判定 + AppBar + autostart 守卫」——那是路由与生命周期的活；
/// 本文件是**纯排版**，把「摆哪、顺序、间距」集中一处之后，页面的注释不必
/// 与排版注释抢篇幅。
library;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../../../core/theme/vv_theme.dart';
import '../../../design_system/widgets/error_banner.dart';
import 'aspice_fallback.dart';
import '../../../design_system/widgets/info_panel.dart';
import '../../../design_system/widgets/protocol_badge.dart';
import '../../../domain/models/connection.dart';
import '../detail_connect.dart';
import '../detail_controller.dart';
import 'password_row.dart';
import 'ticket_card.dart';

/// 详情页主体。数据由页面传进来（页面已经 watch 过），本组件只排版。
///
/// **焦点序即树序**：协议徽标（不可聚焦）→ 票据卡（不可聚焦）→ 信息行复制钮
/// → 密码行眼睛/复制 → 主按钮。⋮ 在 AppBar 里，自然排在内容之前。
/// 02-ux §4.3 要求「`autostart` 期不移焦点」，所以这里不写任何
/// `requestFocus`——首焦点落在返回键（AppBar 的第一个可聚焦项）。
class DetailBody extends ConsumerWidget {
  const DetailBody({
    super.key,
    required this.connection,
    required this.view,
    this.error,
  });

  final Connection connection;

  /// 视图模型。页面在列表未就绪时会给 null——那时整个主体不渲染。
  final DetailView? view;

  /// 错误文案（**只含本条连接的错误**，由页面做过 id 比对）。
  final String? error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = view;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          VVSpace.pageH,
          VVSpace.s2,
          VVSpace.pageH,
          VVSpace.s7,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _head(context),
            const SizedBox(height: VVSpace.s4),
            if (v != null) TicketCard(connectionId: connection.id, view: v),
            const SizedBox(height: VVSpace.s5),
            InfoPanel(
              key: const ValueKey<String>(Keys.detailInfoPanel),
              rows: _rows(),
              header: '连接信息',
            ),
            PasswordRow(
              connectionId: connection.id,
              hasSessionPassword: connection.hasSessionPassword,
            ),
            if (connection.source == ConnectionSource.vvFile) ...[
              const SizedBox(height: VVSpace.s3),
              _hint(
                context,
                Keys.hintVvSource,
                '来自 .vv 文件，原文已脱敏（不含密码）。',
              ),
            ],
            // 会话开关三行**不渲染**（D6）：MVP 原生侧不接这些参数，
            // 渲染出来就是三个点了没反应的开关。改用一行说明。
            const SizedBox(height: VVSpace.s3),
            _hint(context, Keys.hintSessionOpts, '会话选项将在后续版本开放。'),
            const SizedBox(height: VVSpace.s5),
            // 错误条只有一个槽位（02-ux §6「同屏仅 1 条」）：会话启动失败
            // （`session.error`）优先，其次是取票失败（`DetailView.errorText`，
            // 由 9 类 PveError 映射而来）。两者不会同时为真——一次点击只有
            // 一条路径会失败。
            // 内嵌 aSPICE 起不来时的降级块（Q2-A）：紧贴错误条上方，
            // 因为它是错误条那三行字背后的**唯一出路**。
            AspiceFallback(connectionId: connection.id),
            if (_errorOf(v) != null) ...[
              ErrorBanner(
                keyValue: ValueKey<String>(_errorKeyOf(v)),
                message: _errorOf(v)!,
              ),
              const SizedBox(height: VVSpace.s3),
            ],
            if (v != null) _primary(context, ref, v),
          ],
        ),
      ),
    );
  }

  /// 头部：协议徽标（**只读**，D5）+ 标题 + 来源标签。
  ///
  /// **没有 SPICE/VNC 分段控件**（D5）：MVP 内嵌客户端固定拼 `spice://`，
  /// 给一个切不动的控件比不给更糟。
  Widget _head(BuildContext context) {
    return Row(
      children: [
        const ProtocolBadge(
          key: ValueKey<String>(Keys.detailBadge),
          isSpice: true,
          size: ProtocolBadgeSize.large,
        ),
        const SizedBox(width: VVSpace.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                connection.displayTitle,
                key: const ValueKey<String>(Keys.detailTitle),
                style: VVTextStyles.title,
                // 长标题最多两行：详情页标题可能是一整串主机名，
                // 一行截断会丢掉区分度最高的尾部。
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: VVSpace.s1),
              Text(
                DetailInfo.sourceLabel(connection),
                style: VVTextStyles.caption.copyWith(
                  color: context.vvColors.text3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 信息面板的行。恒 6 行，无 fullscreen/usb/audio（TC-094）。
  List<InfoRowData> _rows() {
    return [
      for (final line in DetailInfo.lines(connection))
        InfoRowData(
          label: line.label,
          value: line.value,
          mono: line.mono,
          copyable: line.copyField != null,
          copyFieldKey: line.copyField,
        ),
    ];
  }

  /// 主按钮：5 态外壳，key 随 [DetailAction] 变（TC-085）。
  ///
  /// 禁用只发生在「取票中 / 启动中」：失败时按钮正是「重试」，
  /// 禁用会把用户堵死在页面上。
  Widget _primary(BuildContext context, WidgetRef ref, DetailView v) {
    final busy = v.primaryDisabled;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        key: ValueKey<String>(v.action.key),
        // 取票路径在 `detail_connect.dart`：pve 连接先 `ensureFresh` 再启动，
        // 认证类动作与非 pve 连接原样交给 `DetailActions`（行为零变化）。
        onPressed: busy
            ? null
            : () => DetailConnect.primary(context, ref, connection, v.action),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(VVSize.btnLarge),
        ),
        child: busy
            ? const SizedBox(
                key: ValueKey<String>(Keys.stateRefreshing),
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(v.action.label),
      ),
    );
  }

  /// 错误条文案：会话启动失败优先，其次取票失败（9 类 `PveError` 的映射）。
  String? _errorOf(DetailView? v) => error ?? v?.errorText;

  /// 错误条的 key：会话失败沿用 [Keys.errorBanner]（PR3 的用例按它断言），
  /// 取票失败用 `Keys.errorKey(code)`（A7：8 类错误各有一个 `k_err_*` 落点）。
  String _errorKeyOf(DetailView? v) =>
      error != null ? Keys.errorBanner : (v?.errorKey ?? Keys.errorBanner);

  Widget _hint(BuildContext context, String key, String text) {
    return Text(
      text,
      key: ValueKey<String>(key),
      style: VVTextStyles.caption.copyWith(color: context.vvColors.text3),
    );
  }
}