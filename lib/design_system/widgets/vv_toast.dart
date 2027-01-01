import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';

/// Toast 的语义档位。错误/成功都用反色底，靠前置图标区分。
enum VvToastKind { plain, success, error }

/// Toast：inverse 底 + on-inverse 字、radius 12、padding 9/14、12.5/500。
///
/// 03-ui-design §5.1 与 03-frontend-plan §5.7：
/// - `maxWidth 82%`
/// - `bottom = Dock 总高 84 + 16 = 100`
/// - `duration 2s`，**全局队列同时只 1 条**（由 [VvToastQueue] 实现）
/// - 不夺焦（`Semantics(liveRegion)`），2s 后自动消失
///
/// **为什么从 `ScaffoldMessenger` 改成 `Overlay`**（PR4 修正）：
/// 1. `ScaffoldMessenger` 是**每个 Scaffold 各一份**，而详情页 / 弹层都可能有
///    自己的 `Scaffold`。同一个 [VvToast.show] 在「详情页 → 返回库页」的时序里
///    会被两次 `of(context)` 解析到不同 messenger，于是「同屏只 1 条」失效——
///    两条 toast 一条挂在新 Scaffold、一条还挂在旧的那棵树上，一起可见；
/// 2. 弹层（`showModalBottomSheet`）之上**未必有** Scaffold，`of(context)`
///    在那种上下文会抛；
/// 3. `SnackBar` 有自己的入场动画与 `SafeArea`，跟设计稿的 100dp 底距叠加。
///
/// 换成根 `Overlay` 之后，「同屏 1 条」变成队列的结构性质：队列自己只保留
/// 一个 `OverlayEntry`，新消息**替换**旧条目（并重开 2s 计时），不堆叠。
class VvToast {
  const VvToast._();

  /// 显示一条 toast；会先清掉当前那条，保证同屏只有 1 条。
  ///
  /// 返回的 `void` 与旧版（`ScaffoldFeatureController`）不同：队列接管了生命
  /// 周期，调用点从来没用过那个返回值，留着会诱使别人去 `close()` 一条
  /// 不属于他的 toast。
  static void show(
    BuildContext context, {
    required String message,
    VvToastKind kind = VvToastKind.plain,
    Duration duration = const Duration(seconds: 2),
    // 附加在 toast 容器上的 key（如 `Keys.toastSaved`）。
    //
    // 默认 `Keys.toast`：TC-084 要数「同屏几条」，`k_toast` 就是那个计数口径；
    // 需要区分「是哪一条」时传 `k_toast_saved` / `k_toast_deleted`。
    String? keyValue,
  }) {
    VvToastQueue.instance.show(
      context,
      message: message,
      kind: kind,
      duration: duration,
      keyValue: keyValue ?? Keys.toast,
    );
  }
}

/// 全局单例队列：同时只挂 1 条 toast。
///
/// 为什么是单例而不是 provider：toast 是**跨路由、跨弹层**的最后一层反馈，
/// 它必须比任何一个 `ProviderScope` 子树活得久（弹层被关掉时那条 toast 不能
/// 跟着消失）。单例也让「同屏 1 条」这件事不依赖调用方传对 provider。
class VvToastQueue {
  VvToastQueue._();

  static final VvToastQueue instance = VvToastQueue._();

  OverlayEntry? _entry;
  Timer? _timer;

  

  /// 当前是否有 toast 在屏上（测试钩子）。
  @visibleForTesting
  bool get isShowing => _entry != null;

  /// 显示一条。**先移除旧的**，再挂新的——不做排队等待。
  ///
  /// 选择「替换」而非「排队」的依据是 02-ux §6「同屏仅 1 条错误条」与
  /// TC-084 的期望：用户连点两次保存，看到的应该是**最后那条**结果，
  /// 而不是 2 秒后还在看第一次的旧消息。
  void show(
    BuildContext context, {
    required String message,
    VvToastKind kind = VvToastKind.plain,
    Duration duration = const Duration(seconds: 2),
    String keyValue = Keys.toast,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return; // 页面已卸载：静默丢弃，不抛。

    // 主题与文字缩放必须在**挂 entry 之前**取：Entry 的 builder 用的是
    // 根 Overlay 的 context，那里拿不到调用点的 Theme（根 Overlay 在
    // MaterialApp 之内、但 build 时机不同），提前快照更稳。
    final theme = Theme.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    _remove();
    final entry = OverlayEntry(
      builder: (_) => _ToastHost(
        message: message,
        kind: kind,
        theme: theme,
        textScaler: textScaler,
        bottomInset: bottomInset,
        keyValue: keyValue,
      ),
    );
    // 见 [_onEntryUnmounted]：宿主树被整体拆掉时（退出页面、用例收尾）
    // 靠这条监听撤掉自己的 2s 计时器。
    entry.addListener(() {
      if (!entry.mounted) _onEntryUnmounted(entry);
    });
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(duration, _remove);
  }

  /// 立刻移除（页面 dispose、测试收尾）。
  void clear() => _remove();

  /// entry 从树上摘下来了：如果还是**当前**那条，说明宿主先于 2s 计时器消失，
  /// 计时器必须跟着停。
  ///
  /// 为什么不能省：`OverlayEntry` 只有 `remove()` 能撤掉，而它的 `Timer`
  /// 与宿主树无关。树在 2s 内被拆掉时（详情页删除后 `go('/')`、`pumpWidget`
  /// 换成别的根），这个计时器会**留到用例结束**，flutter_test 的
  /// `_verifyInvariants` 于是报 `A Timer is still pending even after the
  /// widget tree was disposed`——断言其实全过了，红的是收尾。
  ///
  /// 判定用 [_entry] 而不是 entry 自己的 `mounted`：`_remove()` 先摘 entry
  /// 再清字段，`clear()` 之后的回调不该再动状态。
  void _onEntryUnmounted(OverlayEntry entry) {
    if (!identical(_entry, entry)) return;
    _timer?.cancel();
    _timer = null;
    _entry = null;
  }

  void _remove() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }
}

/// toast 的视觉外壳。**不接收手势**（`IgnorePointer`）：
/// 它浮在主按钮上方，若吃掉点击，「保存两次」这类连点会有一半打空。
class _ToastHost extends StatelessWidget {
  const _ToastHost({
    required this.message,
    required this.kind,
    required this.theme,
    required this.textScaler,
    required this.bottomInset,
    required this.keyValue,
  });

  final String message;
  final VvToastKind kind;
  final ThemeData theme;
  final TextScaler textScaler;
  final double bottomInset;
  final String keyValue;

  @override
  Widget build(BuildContext context) {
    final scheme = theme.colorScheme;
    return Positioned(
      // Dock 总高 84 + 16 = 100（02-ux §4.1）；无 Dock 的页面同样适用，
      // 因为按钮族本身就在这个高度区。
      left: 0,
      right: 0,
      bottom: 100 + bottomInset,
      child: IgnorePointer(
        child: Center(
          child: ConstrainedBox(
            // maxWidth 82%
            constraints: const BoxConstraints(maxWidth: 360),
            child: Semantics(
              liveRegion: true,
              child: Container(
                key: ValueKey<String>(keyValue),
                margin: const EdgeInsets.symmetric(horizontal: 34),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: scheme.inverseSurface,
                  borderRadius: BorderRadius.circular(VVRadius.ctrl),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (kind != VvToastKind.plain) ...[
                      Icon(
                        kind == VvToastKind.success
                            ? Icons.check_circle_outline
                            : Icons.error_outline,
                        size: 16,
                        color: scheme.onInverseSurface,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: MediaQuery(
                        // 把调用点的字号设置带进根 Overlay：根 Overlay 不在
                        // 页面子树里，`textScaler` 不一定会继承下来。
                        data: MediaQueryData(textScaler: textScaler),
                        child: Text(
                          message,
                          style: VVTextStyles.btnSm.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: scheme.onInverseSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}