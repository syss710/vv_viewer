import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 设计系统图标名 → 资产路径的映射。
///
/// 枚举而不是字符串，是为了让"引用了不存在的图标"在编译期就报错，
/// 而不是运行时画出一个空白方块。
enum AppIconName {
  protoSpice('ic_proto_spice'),
  protoVnc('ic_proto_vnc'),
  plug('ic_plug'),
  file('ic_file'),
  plus('ic_plus'),
  more('ic_more'),
  arrowLeft('ic_arrow_left'),
  keyboard('ic_keyboard'),
  x('ic_x'),
  copy('ic_copy'),
  check('ic_check'),
  trash('ic_trash'),
  eye('ic_eye'),
  eyeOff('ic_eye_off'),
  alert('ic_alert'),
  info('ic_info'),
  chevDown('ic_chev_down'),
  chevRight('ic_chev_right'),
  clock('ic_clock'),
  refresh('ic_refresh'),
  server('ic_server'),
  lock('ic_lock');

  const AppIconName(this.fileName);

  /// 不含扩展名的文件名，对应 `assets/icons/<fileName>.svg`
  final String fileName;

  String get assetPath => 'assets/icons/$fileName.svg';
}

/// 统一图标封装（03-ui-design §4 交付规范）。
///
/// 关键行为：
/// - SVG 内部写的是 `stroke="currentColor"`，真实颜色由 [color] 通过
///   `ColorFilter.mode(color, BlendMode.srcIn)` 注入
/// - 默认 `excludeFromSemantics: true`：图标几乎总有文字伴随，重复朗读是噪音。
///   纯图标按钮必须显式传 [semanticLabel]
/// - 不写死尺寸：调用方给 [size]，默认 24
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.semanticLabel,
  });

  final AppIconName name;
  final double size;

  /// 为空时取 `IconTheme.of(context).color`，再退到 `colorScheme.onSurfaceVariant`
  final Color? color;

  /// 仅在无伴随文字时提供（纯图标按钮）
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final resolved = color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurfaceVariant;

    return SvgPicture.asset(
      name.assetPath,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(resolved, BlendMode.srcIn),
      excludeFromSemantics: semanticLabel == null,
      semanticsLabel: semanticLabel,
    );
  }
}

/// 空态插画（双色，**不注入 colorFilter**）。
///
/// 03-ui-design §4：插画需双色（primary/teal/border），`colorFilter` 染不出，
/// 因此预出 `empty_light` / `empty_dark` 两份，各 < 3 KB，按主题挑一份。
/// 尺寸遵循 §9：compact 168×128，narrow 140×107，横屏 120×91。
class AppEmptyArt extends StatelessWidget {
  const AppEmptyArt({super.key, this.width, this.height});

  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final asset = isDark
        ? 'assets/icons/empty_dark.svg'
        : 'assets/icons/empty_light.svg';

    return SvgPicture.asset(
      asset,
      width: width ?? 168,
      height: height ?? 128,
      // 双色插画不吃 colorFilter，也不朗读（插画是装饰，标题已表达语义）
      excludeFromSemantics: true,
    );
  }
}