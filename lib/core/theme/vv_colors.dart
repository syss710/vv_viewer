import 'package:flutter/material.dart';

/// HUD 专用玻璃层配色：**恒定深色，不随主题变浅**。
///
/// MVP 不实现 HUD（03-ui-design §11-14：规范保留、MVP 不实现，V1.3 由原生叠加层
/// 渲染），此处仅作为 token 落点，并把同值写入 `hud_tokens.json` 交 Kotlin 侧，
/// 保证未来 V1.3 不需要重新设计色板。
///
/// 不进 [ColorScheme]：它是叠加在**任意远程画面**上的独立层，语义与页面主题无关。
abstract final class AppHudColors {
  /// 顶部悬浮条 / 键盘按钮底：#101214 @82%
  static const glass = Color(0xD1101214);

  /// 延迟胶囊 / 手势提示条底：#101214 @78%
  static const glassSoft = Color(0xC7101214);

  /// 玻璃层 1dp 描边：#FFFFFF @12%
  static const border = Color(0x1FFFFFFF);

  /// 标题、按钮图标
  static const text = Color(0xFFFFFFFF);

  /// 延迟/分辨率等副文本（浅画面上最低 5.80 ✅）
  static const text2 = Color(0xFFC3CCD3);

  /// 在线 LED（+4dp / 18% 外晕）
  static const online = Color(0xFF3DD6C0);

  /// 悬浮条内按钮底：#FFFFFF @8%
  static const keyBg = Color(0x14FFFFFF);
}

/// M3 `ColorScheme` 覆盖不到的 6 个颜色槽位。
///
/// **为什么必须走 ThemeExtension**（03-ui-design §1）：
/// M3 `ColorScheme` 只有 primary/secondary/tertiary/error 四组槽位，没有
/// hover/pressed 变体、没有「第三级文本色」与「进度轨道」槽位。写进 ColorScheme
/// 会语义错位（把 `text3` 塞进 `onSurfaceVariant` 就失去 text-2/text-3 区分），
/// 写死常量则深色失效。因此固定这 6 个字段走扩展；能被 M3 语义槽位承载的
/// （primarySoft → primaryContainer、onDanger → onError、text2 → onSurfaceVariant）
/// 仍走 ColorScheme。
@immutable
class VVColors extends ThemeExtension<VVColors> {
  const VVColors({
    required this.primaryHover,
    required this.primaryPressed,
    required this.text3,
    required this.track,
    required this.bgElevated,
    required this.focusRing,
  });

  /// 悬停（仅外接键鼠 / DeX 生效）
  final Color primaryHover;

  /// 按下态填充
  final Color primaryPressed;

  /// 标签、时间、脚注（M3 无第三文本槽）
  final Color text3;

  /// 票据进度条轨道。深色必须用本值：比 surface-2 亮一档（1.26），
  /// 用 surface-2 只有 1.10，6dp 细线几乎看不见（§7 第 16 项）
  final Color track;

  /// 顶栏/侧栏底色（MVP 页面不用，预留）
  final Color bgElevated;

  /// 焦点环，2dp、offset 2dp
  final Color focusRing;

  static const light = VVColors(
    primaryHover: Color(0xFFA83609),
    primaryPressed: Color(0xFF8F2D06),
    text3: Color(0xFF6A6255),
    track: Color(0xFFEFEBE1),
    bgElevated: Color(0xFFFBF9F4),
    focusRing: Color(0xFFC2410C),
  );

  static const dark = VVColors(
    primaryHover: Color(0xFFFF8D5E),
    primaryPressed: Color(0xFFEA6634),
    text3: Color(0xFFA0988A),
    track: Color(0xFF322E28),
    bgElevated: Color(0xFF191816),
    focusRing: Color(0xFFFF7A45),
  );

  @override
  VVColors copyWith({
    Color? primaryHover,
    Color? primaryPressed,
    Color? text3,
    Color? track,
    Color? bgElevated,
    Color? focusRing,
  }) =>
      VVColors(
        primaryHover: primaryHover ?? this.primaryHover,
        primaryPressed: primaryPressed ?? this.primaryPressed,
        text3: text3 ?? this.text3,
        track: track ?? this.track,
        bgElevated: bgElevated ?? this.bgElevated,
        focusRing: focusRing ?? this.focusRing,
      );

  @override
  VVColors lerp(VVColors? other, double t) {
    if (other == null) {
      return this;
    }
    return VVColors(
      primaryHover: Color.lerp(primaryHover, other.primaryHover, t)!,
      primaryPressed: Color.lerp(primaryPressed, other.primaryPressed, t)!,
      text3: Color.lerp(text3, other.text3, t)!,
      track: Color.lerp(track, other.track, t)!,
      bgElevated: Color.lerp(bgElevated, other.bgElevated, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
    );
  }
}