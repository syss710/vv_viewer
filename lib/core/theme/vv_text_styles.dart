import 'package:flutter/material.dart';

/// 字阶 token（03-ui-design §2.2，数值为原型实测值）。
///
/// 每个 token 的 `letterSpacing` 由「字距(em) × 字号」算出，直接写 px——
/// Flutter 的 `letterSpacing` 是逻辑像素，没有 em 单位。
///
/// **大小写**：`labelCaps` / `monoLabel` 的文案本身存储为大写拉丁或中文，
/// 不用 text-transform（Flutter 无此能力）；`letterSpacing` 只在这两类加，
/// 正文与数字**不加**。
abstract final class VVTextStyles {
  /// 等宽字体族名。随包 3 静态子集（500/600/700），见 assets/fonts。
  static const monoFamily = 'VVMono';

  /// 中文回退链（不随包，走系统：Android 系统 CJK 默认即 Noto Sans CJK SC）。
  ///
  /// **不要**把 `Noto Sans SC` 写进 `TextTheme.families`，否则每次渲染都先查
  /// 一个不存在的族再回落，白白多一跳。
  static const fallback = <String>[
    'Noto Sans SC',
    'Noto Sans CJK SC',
    'HarmonyOS Sans SC',
    'PingFang SC',
  ];

  /// 数字等宽特性：所有计数器、倒计时、百分比、host:port、VMID、端口都要带，
  /// 否则改时间/端口时整行会左右跳动。
  static const tabular = <FontFeature>[FontFeature.tabularFigures()];

  // ---- 展示级 ----
  /// 连接库页面标题「连接」31/700/-1.09/1.10
  static const display = TextStyle(
    fontSize: 31,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.09,
    height: 1.10,
  );

  /// 窄屏标题（<360dp 降到 28 单行，§9）
  static const displayNarrow = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.98,
    height: 1.10,
  );

  /// 详情页主标题 23/700/-0.58/1.22
  static const titleLg = TextStyle(
    fontSize: 23,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.58,
    height: 1.22,
  );

  /// 空态标题 21/700/-0.42/1.25
  static const title = TextStyle(
    fontSize: 21,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.42,
    height: 1.25,
  );

  /// 确认框标题 17/700/-0.17/1.25
  static const titleMd = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.17,
    height: 1.25,
  );

  /// 弹层标题、导航栏标题 16.5/600/-0.25/1.25
  static const heading = TextStyle(
    fontSize: 16.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.25,
    height: 1.25,
  );

  /// ConnectionRow 标题 15/600/-0.15/1.25
  static const rowTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.15,
    height: 1.25,
  );

  // ---- 正文级 ----
  /// 表单输入值 15.5/500/-0.08/1.30
  static const input = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.08,
    height: 1.30,
  );

  /// 表单输入值的 mono 变体（host:port 等）14.5/500
  static const inputMono = TextStyle(
    fontFamily: monoFamily,
    fontSize: 14.5,
    fontWeight: FontWeight.w500,
    height: 1.30,
    fontFeatures: tabular,
  );

  /// 常规按钮 14/600/0/1.00
  static const btn = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.00,
  );

  /// 大号按钮 15.5/600
  static const btnLg = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    height: 1.00,
  );

  /// 小号按钮 12.5/600
  static const btnSm = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    height: 1.00,
  );

  /// 引导说明、空态两行、确认正文 13/400/1.65
  ///
  /// 注意：方案原写 15/400/1.55 已按原型修正为 13/1.65（§11-4）；
  /// 15/600 是列表标题 [rowTitle]，不是正文。
  static const body = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.65,
  );

  /// 信息面板键、弹层文本按钮 13/600/1.45
  static const bodyStrong = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );

  /// 元信息行、协议标签旁参数 12/400/1.45
  static const meta = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );

  /// 字段提示/错误、脚注、票据说明 11.5/400/1.55
  static const caption = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w400,
    height: 1.55,
  );

  /// 字段标签、CHIP 11/500/+0.22/1.35
  static const micro = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.22,
    height: 1.35,
  );

  /// SectionHeader、设置分组标题 11.5/700/+0.92/1.30
  static const labelCaps = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.92,
    height: 1.30,
  );

  // ---- 等宽级 ----
  /// 分组标签「今天 / 更早」、协议文字标签 9.5/700/+1.24/1.20
  static const monoLabel = TextStyle(
    fontFamily: monoFamily,
    fontSize: 9.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.24,
    height: 1.20,
    fontFeatures: tabular,
  );

  /// 元信息里的 SPICE / VNC 文字 9.5/700/+0.57/1.20
  static const monoCaps = TextStyle(
    fontFamily: monoFamily,
    fontSize: 9.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.57,
    height: 1.20,
    fontFeatures: tabular,
  );

  /// 票据倒计时 00:38 —— 19/600/+0.19/1.00
  static const monoLg = TextStyle(
    fontFamily: monoFamily,
    fontSize: 19,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.19,
    height: 1.00,
    fontFeatures: tabular,
  );

  /// host:port、信息面板 mono 值 12.5/500/1.30
  static const monoS = TextStyle(
    fontFamily: monoFamily,
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    height: 1.30,
    fontFeatures: tabular,
  );
}

/// 组装 M3 [TextTheme]。
///
/// M3 的 15 个槽位与设计 token 不是一一对应，映射关系取「字号最接近且语义相符」：
/// displayLarge←display、headlineMedium←titleLg、titleLarge←title、
/// titleMedium←titleMd、titleSmall←heading、bodyLarge←input、bodyMedium←body、
/// bodySmall←meta、labelLarge←btn、labelMedium←micro、labelSmall←caption。
/// 其余业务专用 token（mono*、labelCaps、rowTitle 等）直接引用 [VVTextStyles]，
/// 不硬塞进 TextTheme，避免语义漂移。
abstract final class VVTextTheme {
  static const light = TextTheme(
    displayLarge: VVTextStyles.display,
    displayMedium: VVTextStyles.titleLg,
    displaySmall: VVTextStyles.title,
    headlineLarge: VVTextStyles.titleLg,
    headlineMedium: VVTextStyles.title,
    headlineSmall: VVTextStyles.titleMd,
    titleLarge: VVTextStyles.title,
    titleMedium: VVTextStyles.titleMd,
    titleSmall: VVTextStyles.heading,
    bodyLarge: VVTextStyles.input,
    bodyMedium: VVTextStyles.body,
    bodySmall: VVTextStyles.meta,
    labelLarge: VVTextStyles.btn,
    labelMedium: VVTextStyles.micro,
    labelSmall: VVTextStyles.caption,
  );

  static const dark = light;
}