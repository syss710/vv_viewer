import 'package:flutter/material.dart';

import 'vv_colors.dart';

/// 显式 [ColorScheme]，**禁止使用 `ColorScheme.fromSeed`**（03-ui-design §1 verdict）。
///
/// `fromSeed` 会按 M3 算法派生色阶，把设计给的 34 个实测色全部替换成算法近似值，
/// 导致对比度余量（如 teal/teal-soft 仅 4.75）被算法吃掉。这里逐字段填真实值。
///
/// 槽位归属依据（§1「为什么必须走 ThemeExtension」）：
/// - 能被 M3 语义槽位承载的走 ColorScheme：primarySoft → primaryContainer、
///   onDanger → onError、text2 → onSurfaceVariant、track 之外的层级 → surfaceContainer*
/// - hover/pressed、text3、track、bgElevated、focusRing 走 [VVColors]
/// - HUD 七项走 [AppHudColors]（恒定深色，不进 ColorScheme）
abstract final class VVColorScheme {
  /// 浅色（暖纸底）
  static const light = ColorScheme(
    brightness: Brightness.light,
    // primary：主按钮、选中、焦点环、圆形连接按钮 hover
    primary: Color(0xFFC2410C),
    onPrimary: Color(0xFFFFFFFF),
    // primary-soft：协议徽标底、圆形连接钮底、主色 chip 底
    primaryContainer: Color(0xFFFBE5D8),
    onPrimaryContainer: Color(0xFF6B2306),
    // teal：在线、票据有效、复制成功、进度条有效段
    secondary: Color(0xFF0E7466),
    onSecondary: Color(0xFFFFFFFF),
    // teal-soft：VNC 徽标底、链路状态底
    secondaryContainer: Color(0xFFD9F0EA),
    onSecondaryContainer: Color(0xFF08453C),
    // amber：需登录、即将过期、提示条文字
    tertiary: Color(0xFF8F5504),
    tertiaryContainer: Color(0xFFFAEACB),
    // on-amber-bg = amber 值（实测 5.10 ✅）
    onTertiaryContainer: Color(0xFF8F5504),
    // danger：过期、删除、校验错误
    error: Color(0xFFB42318),
    onError: Color(0xFFFFFFFF),
    // danger-bg：危险标签/错误条底
    errorContainer: Color(0xFFFBE1DC),
    onErrorContainer: Color(0xFF7A130B),
    // bg：页面底色、Dock/弹层底
    surface: Color(0xFFF6F3EC),
    // text：标题、关键数值
    onSurface: Color(0xFF1D1B17),
    // text-2：正文说明
    onSurfaceVariant: Color(0xFF5A5448),
    // surface：列表组、表单组、信息面板、票据卡、弹层正文底
    surfaceContainerLow: Color(0xFFFFFDF8),
    // surface-2：次级填充、筛选底、开关轨道、segmented 底
    surfaceContainer: Color(0xFFEFEBE1),
    // surface-3：悬停层、开关关态轨道、spinner 环
    surfaceContainerHigh: Color(0xFFE5DFD3),
    surfaceContainerHighest: Color(0xFFE5DFD3),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    // border：1dp 描边、分隔线
    outlineVariant: Color(0xFFDED7C9),
    // border-strong：悬停描边、拖拽条、分隔符 .sep
    outline: Color(0xFFC7BFAE),
    // inverse：Toast 底
    inverseSurface: Color(0xFF1D1B17),
    onInverseSurface: Color(0xFFFFFDF8),
    // 弹层遮罩，不随主题变
    scrim: Color(0x750C0A08),
    shadow: Color(0xFF000000),
    // 强制透明：关闭 M3 elevation 染色（那 8% tint 会污染暖灰，§3）
    surfaceTint: Colors.transparent,
  );

  /// 深色（暖黑底）
  static const dark = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFFF7A45),
    // on-primary 深色为深字：白字在 #FF7A45 上仅 2.38 ❌
    onPrimary: Color(0xFF2A0D00),
    primaryContainer: Color(0xFF3D1D0F),
    onPrimaryContainer: Color(0xFFFFC8B0),
    secondary: Color(0xFF45D6BF),
    onSecondary: Color(0xFF06231F),
    secondaryContainer: Color(0xFF113A33),
    onSecondaryContainer: Color(0xFFA9F2E5),
    tertiary: Color(0xFFF0B657),
    tertiaryContainer: Color(0xFF3A2A0C),
    onTertiaryContainer: Color(0xFFF0B657),
    error: Color(0xFFFF8478),
    // on-danger 深色必须深字：白字仅 2.38 ❌，本值 7.80 ✅（§7 第 10 项）
    onError: Color(0xFF2A0704),
    errorContainer: Color(0xFF421813),
    onErrorContainer: Color(0xFFFFC4BD),
    surface: Color(0xFF131211),
    onSurface: Color(0xFFF3EFE6),
    onSurfaceVariant: Color(0xFFB6AE9F),
    surfaceContainerLow: Color(0xFF1E1C19),
    surfaceContainer: Color(0xFF272420),
    surfaceContainerHigh: Color(0xFF322E28),
    surfaceContainerHighest: Color(0xFF322E28),
    surfaceContainerLowest: Color(0xFF0D0C0B),
    outlineVariant: Color(0xFF38332C),
    outline: Color(0xFF4D463C),
    inverseSurface: Color(0xFFF3EFE6),
    onInverseSurface: Color(0xFF1D1B17),
    scrim: Color(0x750C0A08),
    shadow: Color(0xFF000000),
    surfaceTint: Colors.transparent,
  );
}