import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_durations.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_theme.dart';
import '../icons/app_icon.dart';

/// 复制按钮：视觉 30×30 r8、图标 15；成功后切 teal + ic_check，1.2s 回退。
///
/// 03-ui-design §5.1：
/// - 触控热区必须外扩到 **48**（`Padding(9)` + `HitTestBehavior.opaque`），
///   视觉尺寸只有 30 但有 9dp 透明外圈吃事件
/// - 图标切换用 `AnimatedSwitcher(150ms)`；回退是 `Timer` 不是动画
/// - 默认色 `text-3`，成功色 `teal`
class CopyButton extends StatefulWidget {
  const CopyButton({
    super.key,
    required this.text,
    this.semanticLabel = '复制',
  });

  /// 要写入剪贴板的内容。**调用方保证不含密码**（UX 4.3）
  final String text;

  final String semanticLabel;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _copied = false;
  Timer? _revert;

  @override
  void dispose() {
    _revert?.cancel();
    super.dispose();
  }

  Future<void> _onTap() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) {
      return;
    }
    setState(() => _copied = true);
    _revert?.cancel();
    // 回退靠 Timer，不是动画（§8「复制成功图标切换」行）
    _revert = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dur = AppDurations.of(context);
    // 默认色取 text-3（M3 无第三文本槽，走 VVColors 扩展）；
    // 成功色取 teal = secondary
    final color = _copied ? scheme.secondary : context.vvColors.text3;

    return Semantics(
      button: true,
      label: _copied ? '已复制' : widget.semanticLabel,
      child: SizedBox(
        width: VVSize.copyBtnHit,
        height: VVSize.copyBtnHit,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _onTap,
          child: Center(
            child: AnimatedContainer(
              duration: dur.stateChange,
              curve: Curves.easeOut,
              width: VVSize.copyBtn,
              height: VVSize.copyBtn,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(VVRadius.xs),
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: dur.copyIcon,
                child: AppIcon(
                  _copied ? AppIconName.check : AppIconName.copy,
                  key: ValueKey<bool>(_copied),
                  size: 15,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}