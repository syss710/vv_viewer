import 'package:flutter/material.dart';

/// 动效时长 token（03-ui-design §8）。
///
/// **统一入口**：所有隐式动画都通过 `AppDurations.of(context)` 取时长，不要在
/// 各组件里各写一份 `MediaQuery.disableAnimations` 判断。
///
/// 当系统开启「减少动效」时，除 spinner（进度指示，属必要动态）外一律降级为
/// `Duration.zero` 或 ≤100ms 纯透明度过渡。
@immutable
class AppDurations {
  const AppDurations({
    required this.stateChange,
    required this.stateChangeLong,
    required this.press,
    required this.pageEnter,
    required this.sheetEnter,
    required this.sheetExit,
    required this.scrim,
    required this.meterTween,
    required this.meterColor,
    required this.switchSlide,
    required this.expand,
    required this.copyIcon,
    required this.spinnerPeriod,
    required this.spinnerDelay,
    required this.spinnerMinVisible,
    required this.highlightHold,
  });

  /// 状态变化（色/边框/背景）150ms easeOut
  final Duration stateChange;

  /// 提示条出现 180ms
  final Duration stateChangeLong;

  /// 按压反馈（缩放）120ms
  final Duration press;

  /// 页面进入 280ms Cubic(0.22,1,0.36,1)
  final Duration pageEnter;

  /// 弹层上滑 320ms
  final Duration sheetEnter;

  /// 弹层退场 200ms
  final Duration sheetExit;

  /// 遮罩淡入 200ms
  final Duration scrim;

  /// 票据条每秒补间 1000ms linear
  final Duration meterTween;

  /// 票据条换色 300ms
  final Duration meterColor;

  /// 开关滑块 200ms
  final Duration switchSlide;

  /// 折叠展开 200ms
  final Duration expand;

  /// 复制成功图标切换 150ms（1.2s 后回退由 Timer 控制，非动画）
  final Duration copyIcon;

  /// spinner 700ms/圈
  final Duration spinnerPeriod;

  /// spinner >120ms 才出现（避免一闪而过）
  final Duration spinnerDelay;

  /// spinner 出现后最短显示 400ms（避免闪）
  final Duration spinnerMinVisible;

  /// 保存后列表定位高亮保持 1.5s
  final Duration highlightHold;

  /// 名义值（无系统偏好时）
  static const nominal = AppDurations(
    stateChange: Duration(milliseconds: 150),
    stateChangeLong: Duration(milliseconds: 180),
    press: Duration(milliseconds: 120),
    pageEnter: Duration(milliseconds: 280),
    sheetEnter: Duration(milliseconds: 320),
    sheetExit: Duration(milliseconds: 200),
    scrim: Duration(milliseconds: 200),
    meterTween: Duration(milliseconds: 1000),
    meterColor: Duration(milliseconds: 300),
    switchSlide: Duration(milliseconds: 200),
    expand: Duration(milliseconds: 200),
    copyIcon: Duration(milliseconds: 150),
    spinnerPeriod: Duration(milliseconds: 700),
    spinnerDelay: Duration(milliseconds: 120),
    spinnerMinVisible: Duration(milliseconds: 400),
    highlightHold: Duration(milliseconds: 1500),
  );

  /// 减少动效模式：取消位移/缩放，仅保留 ≤100ms 透明度。
  ///
  /// spinner 三项（period/delay/minVisible）刻意保留名义值——它是进度指示而非
  /// 装饰，停转会让用户无法判断是否在工作。
  static const reduced = AppDurations(
    stateChange: Duration.zero,
    stateChangeLong: Duration.zero,
    press: Duration.zero,
    pageEnter: Duration(milliseconds: 100),
    sheetEnter: Duration(milliseconds: 100),
    sheetExit: Duration(milliseconds: 100),
    scrim: Duration(milliseconds: 100),
    meterTween: Duration.zero,
    meterColor: Duration.zero,
    switchSlide: Duration.zero,
    expand: Duration.zero,
    copyIcon: Duration.zero,
    spinnerPeriod: Duration(milliseconds: 700),
    spinnerDelay: Duration(milliseconds: 120),
    spinnerMinVisible: Duration(milliseconds: 400),
    highlightHold: Duration(milliseconds: 1500),
  );

  /// 从上下文解析：读 `MediaQuery.disableAnimationsOf`。
  static AppDurations of(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context) ? reduced : nominal;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppDurations &&
          stateChange == other.stateChange &&
          stateChangeLong == other.stateChangeLong &&
          press == other.press &&
          pageEnter == other.pageEnter &&
          sheetEnter == other.sheetEnter &&
          sheetExit == other.sheetExit &&
          scrim == other.scrim &&
          meterTween == other.meterTween &&
          meterColor == other.meterColor &&
          switchSlide == other.switchSlide &&
          expand == other.expand &&
          copyIcon == other.copyIcon &&
          spinnerPeriod == other.spinnerPeriod &&
          spinnerDelay == other.spinnerDelay &&
          spinnerMinVisible == other.spinnerMinVisible &&
          highlightHold == other.highlightHold;

  @override
  int get hashCode => Object.hash(
        stateChange,
        stateChangeLong,
        press,
        pageEnter,
        sheetEnter,
        sheetExit,
        scrim,
        meterTween,
        meterColor,
        switchSlide,
        expand,
        copyIcon,
        spinnerPeriod,
        spinnerDelay,
        spinnerMinVisible,
        highlightHold,
      );
}

/// 曲线 token（与 [AppDurations] 配套）。
abstract final class AppCurves {
  /// 页面进入 / 弹层上滑：`Cubic(0.22, 1, 0.36, 1)`
  static const emphasized = Cubic(0.22, 1, 0.36, 1);

  /// 票据条收缩：linear（每秒补齐，不能有缓动否则会「追不上」）
  static const meter = Curves.linear;

  /// 按压缩放大/小
  static const pressScale = 0.982;
  static const pressScaleRound = 0.94;
}