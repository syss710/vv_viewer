import 'package:flutter/material.dart';

import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';
import '../../core/theme/vv_theme.dart';
import 'conn_go_button.dart';
import 'protocol_badge.dart';

/// 连接行：minHeight **68**、内边距 `13/12/13/14`、图标 42、gap 12。
///
/// 03-ui-design §5.1 的**双热区**要求（这是最容易实现错的一条）：
/// - 整行可点（进详情），圆钮可点（直接连接）
/// - 圆钮视觉只有 38、热区 48，外扩出的透明区域必须**消费**事件不穿透整行
/// - 实现落在 [ConnGoButton]（`HitTestBehavior.opaque`）
///
/// §10-6：副标题 `SPICE · pve-01 / VM 107` 必须等宽且数字 tabular，
/// 否则改时间/端口时整行左右跳动。
class ConnectionRow extends StatelessWidget {
  const ConnectionRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.isSpice,
    required this.onTap,
    this.onConnect,
    this.trailingLabel,
    this.chip,
    this.connGoState = ConnGoState.idle,
    this.connectKey,
  });

  final String title;

  /// 副标题，如 `pve-01 / VM 107`。由调用方拼装并决定哪些段用 mono。
  final String subtitle;

  final bool isSpice;
  final VoidCallback onTap;

  /// 为 null 时不渲染圆钮（如「不可用」场景）
  final VoidCallback? onConnect;

  /// 标题右侧的时间/元信息（如 `2 小时前`）
  final String? trailingLabel;

  /// 元信息右侧的状态胶囊
  final Widget? chip;

  final ConnGoState connGoState;

  /// 圆钮的定位 key（形如 `k_connection_go_<id>`）。
  ///
  /// 由调用方传入而不是在这里包一层 `ValueKey`：设计系统不认识业务 key
  /// 常量（G7-L3），也拿不到连接 id。A1 / TC-077 必须能单独定位圆钮，
  /// 否则「点圆钮只触发一次」这条断言没有落点。
  final Key? connectKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      label: '$title，$subtitle',
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: scheme.surfaceContainerHigh,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: VVSize.rowMinHeight),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 14,
              top: 13,
              end: 12,
              bottom: 13,
            ),
            child: Row(
              children: [
                ProtocolBadge(isSpice: isSpice),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: VVTextStyles.rowTitle.copyWith(
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          if (trailingLabel != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              trailingLabel!,
                              style: VVTextStyles.micro.copyWith(
                                color: context.vvColors.text3,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: VVTextStyles.monoS.copyWith(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (chip != null) ...[
                            const SizedBox(width: 6),
                            chip!,
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (onConnect != null) ...[
                  const SizedBox(width: 10),
                  ConnGoButton(
                    key: connectKey,
                    state: connGoState,
                    onTap: onConnect,
                    semanticLabel: '连接到 $title',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}