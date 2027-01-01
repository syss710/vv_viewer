import 'package:flutter/material.dart';

import 'app_durations.dart';
import 'vv_color_scheme.dart';
import 'vv_colors.dart';
import 'vv_metrics.dart';
import 'vv_text_styles.dart';

/// 主题组装。浅/深两套，均为 `useMaterial3: true` + `elevation 0`。
///
/// 关键决策（03-ui-design §1/§2/§3）：
/// - **不用** `ColorScheme.fromSeed`：会算法派生色阶，吃掉对比度余量
/// - **`surfaceTint: transparent`**：关掉 M3 elevation 的 8% 染色，否则暖灰被污染
/// - **`fontFamily: null`**：让平台默认字体走拉丁（Roboto），CJK 由
///   [VVTextStyles.fallback] 系统回落，不硬打包 Noto Sans SC（省 3–9 MB）
/// - **`splashFactory: NoSplash`**：M3 默认涟漪半径与色不可控，改由 overlay 色表达
/// - 阴影只保留 5 类例外，其余 `elevation: 0` + 1dp border
abstract final class VVTheme {
  static ThemeData get light => _build(Brightness.light);

  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final scheme = isLight ? VVColorScheme.light : VVColorScheme.dark;
    final vvColors = isLight ? VVColors.light : VVColors.dark;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      // 不指定 fontFamily：拉丁走平台默认，CJK 靠 fallback 链回落
      fontFamily: null,
      fontFamilyFallback: VVTextStyles.fallback,
      textTheme: _withFallback(isLight ? VVTextTheme.light : VVTextTheme.dark),
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      // M3 全局关涟漪
      splashFactory: NoSplash.splashFactory,
      // 文字缩放不受阻：全项目禁止 removeTextScaling / FittedBox 抵抗放大
      visualDensity: VisualDensity.standard,
      extensions: <ThemeExtension<dynamic>>[vvColors],
      dividerTheme: DividerThemeData(
        // 高度 1 不含额外间距；默认 16 会破坏 68dp 行高
        space: VVBorder.width,
        thickness: VVBorder.width,
        color: scheme.outlineVariant,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(VVRadius.dialog)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(VVRadius.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: VVTextStyles.btnSm.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: scheme.onInverseSurface,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(VVRadius.ctrl)),
        ),
      ),
      // 输入框：设计是「无框行式」，边框一律由 FieldGroup 的 1dp 分隔线承担，
      // 因此这里把 InputDecoration 的 border 全部置空，避免默认 underline 干扰。
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.zero,
      ),
    );
  }

  /// 给每个 TextStyle 补上 fallback 链与继承基准色。
  ///
  /// TextTheme 里的样式不带颜色（由 `DefaultTextStyle`/组件决定），这里只补
  /// `fontFamilyFallback`，保证中文在 CJK 系统字体上渲染。
  static TextTheme _withFallback(TextTheme base) {
    TextStyle? f(TextStyle? s) => s?.copyWith(
          fontFamilyFallback: VVTextStyles.fallback,
        );
    return base.copyWith(
      displayLarge: f(base.displayLarge),
      displayMedium: f(base.displayMedium),
      displaySmall: f(base.displaySmall),
      headlineLarge: f(base.headlineLarge),
      headlineMedium: f(base.headlineMedium),
      headlineSmall: f(base.headlineSmall),
      titleLarge: f(base.titleLarge),
      titleMedium: f(base.titleMedium),
      titleSmall: f(base.titleSmall),
      bodyLarge: f(base.bodyLarge),
      bodyMedium: f(base.bodyMedium),
      bodySmall: f(base.bodySmall),
      labelLarge: f(base.labelLarge),
      labelMedium: f(base.labelMedium),
      labelSmall: f(base.labelSmall),
    );
  }
}

/// 便捷取扩展：`context.vvColors.text3`、`context.durations.stateChange`
extension VVThemeContext on BuildContext {
  VVColors get vvColors => Theme.of(this).extension<VVColors>()!;

  ColorScheme get scheme => Theme.of(this).colorScheme;

  /// 统一动效入口：内部读 `MediaQuery.disableAnimationsOf`，
  /// 组件层不要各写一份判断（03-ui-design §8 实现要求）。
  AppDurations get durations => AppDurations.of(this);
}