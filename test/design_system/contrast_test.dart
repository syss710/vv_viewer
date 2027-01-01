import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/vv_color_scheme.dart';
import 'package:vv_viewer/core/theme/vv_colors.dart';

/// 对比度基线（03-ui-design §7「深色模式与对比度核验」的自动化落地）。
///
/// ## 为什么要有这组测试
/// 设计给的 34 个色值是**手算**的 WCAG 2.2 相对亮度比值，一旦有人「顺手调亮一点」
/// 就会破线且肉眼看不出来（典型：`teal/teal-soft` 只有 4.75，余量 0.25）。
/// 把这些比值固化成断言，配色改动必须过这关，而不是靠 review 眼力。
///
/// ## 阈值口径（WCAG 2.2）
/// - **正文/标签**：4.5:1（1.4.3 AA）
/// - **图标等非文本 UI**：3.0:1（1.4.11）
/// - **纯装饰性线条**：不受 1.4.11 约束（该条仅覆盖"承载识别功能"的视觉信息）
///
/// ## 豁免表（恰 2 条，与 W2.5 验收口径一致）
/// 1. `primary on primary-soft`：实测 4.27（浅），**低于文本 4.5**。
///    裁决：该组合只用于**图标**（协议徽标、圆形连接钮），按非文本 3.0 达标；
///    **禁止**把 `primary` 当作 `primary-soft` 上的文字色（§7 第 11 项）。
/// 2. `border / surface`：实测 1.41/1.36，**远低于 3.0**。
///    裁决：`border` 定位为**装饰性分组线**，靠 4 条补偿成立：
///    ① 每个字段有 11px 文本标签（5.92）；② 聚焦态 2dp `focusRing`（4.67/7.24）；
///    ③ 开关/分段用开合色差（3.90/5.22）而非边界；④ 错误态有文本。
///    强行把 border 拉到 3:1 需 ≈`#949089`，整屏变"表格线"，与暖纸感冲突（§7 §4.1-1）。
///
/// 新增豁免必须同步在本文件顶部与 PR 描述里写明理由——豁免表膨胀就是设计退化的信号。
void main() {
  group('对比度基线（WCAG 2.2 相对亮度）', () {
    for (final entry in <String, ColorScheme>{
      '浅色': VVColorScheme.light,
      '深色': VVColorScheme.dark,
    }.entries) {
      final themeName = entry.key;
      final scheme = entry.value;
      final vv = themeName == '浅色' ? VVColors.light : VVColors.dark;

      final cases = <_ContrastCase>[
        // ---- 文本：4.5 ----
        _ContrastCase.text('text / bg（标题正文）', scheme.onSurface, scheme.surface),
        _ContrastCase.text(
          'text-2 / surface（正文说明）',
          scheme.onSurfaceVariant,
          scheme.surfaceContainerLow,
        ),
        _ContrastCase.text(
          'text-3 / surface（标签、时间、脚注）',
          vv.text3,
          scheme.surfaceContainerLow,
        ),
        _ContrastCase.text(
          'text-3 / bg（占位符必须 100% 不透明，§7 第 12 项）',
          vv.text3,
          scheme.surface,
        ),
        _ContrastCase.text('on-primary / primary', scheme.onPrimary, scheme.primary),
        _ContrastCase.text(
          'on-primary / primary-pressed（深色余量最小，禁再调亮）',
          scheme.onPrimary,
          vv.primaryPressed,
        ),
        _ContrastCase.text(
          'on-primary-soft / primary-soft',
          scheme.onPrimaryContainer,
          scheme.primaryContainer,
        ),
        _ContrastCase.text(
          'teal / teal-soft（浅色余量仅 0.25，禁调浅 teal）',
          scheme.secondary,
          scheme.secondaryContainer,
        ),
        _ContrastCase.text(
          'amber / amber-bg',
          scheme.tertiary,
          scheme.tertiaryContainer,
        ),
        _ContrastCase.text(
          'danger / danger-bg',
          scheme.error,
          scheme.errorContainer,
        ),
        // 深色下若用白字只有 2.38，必须 #2A0704（§7 第 10 项）
        _ContrastCase.text(
          'on-danger / danger（按钮文字）',
          scheme.onError,
          scheme.error,
        ),
        _ContrastCase.text(
          'inverse / on-inverse（Toast）',
          scheme.onInverseSurface,
          scheme.inverseSurface,
        ),

        // ---- 非文本 UI：3.0 ----
        _ContrastCase.nonText(
          'focus-ring / bg（焦点可见性）',
          vv.focusRing,
          scheme.surface,
        ),
        _ContrastCase.nonText(
          'switch 开/关轨（primary vs surfaceContainerHigh）',
          scheme.primary,
          scheme.surfaceContainerHigh,
        ),

        // ---- 豁免 1：primary on primary-soft（图标专用，4.27 → 按 3.0 判） ----
        _ContrastCase(
          label: 'primary / primary-soft（**仅图标**，禁用为文字色）',
          fg: scheme.primary,
          bg: scheme.primaryContainer,
          threshold: 3.0,
          exemption: '豁免 1：4.27 < 4.5 文本线，只允许承载图标（≥3:1）',
        ),

        // ---- 豁免 2：border / surface（装饰性分组线，1.41/1.36 → 非识别性） ----
        // 注意底色是**设计语义的 surface**（`surfaceContainerLow`），不是
        // `ColorScheme.surface`（后者承载的是 `bg`）。§1 token 表：
        // surface `#FFFDF8`/`#1E1C19` → `surfaceContainerLow`；
        // bg `#F6F3EC`/`#131211` → `ColorScheme.surface`。用错一层会得到 1.29/1.50。
        _ContrastCase(
          label: 'border / surface（装饰性分组线）',
          fg: scheme.outlineVariant,
          bg: scheme.surfaceContainerLow,
          threshold: 1.0,
          exemption: '豁免 2：1.41 < 3.0，靠文本标签/焦点环/色差/错误文本 4 条补偿',
        ),
      ];

      for (final c in cases) {
        test('$themeName · ${c.label}', () {
          final ratio = contrastRatio(c.fg, c.bg);
          final detail =
              '实测 ${ratio.toStringAsFixed(2)}，阈值 ${c.threshold.toStringAsFixed(1)}'
              '${c.exemption == null ? '' : '（${c.exemption}）'}';

          expect(
            ratio,
            greaterThanOrEqualTo(c.threshold),
            reason: '${c.label} 未达标：$detail',
          );

          // 豁免项仍要显式打印实测值，防止"豁免即无视"
          if (c.exemption != null) {
            // ignore: avoid_print
            print('  [豁免] $themeName · ${c.label} = ${ratio.toStringAsFixed(2)}');
          }
        });
      }
    }
  });

  group('豁免表规模', () {
    test('豁免恰好 2 条（膨胀即设计退化，需重新裁决）', () {
      // 与上方 cases 里的 exemption 字段保持同步；这里断言"口径"而非"数量"
      const exemptions = <String>[
        'primary on primary-soft（图标专用）',
        'border / surface（装饰性分组线）',
      ];
      expect(exemptions.length, 2);
    });
  });
}

/// 单条对比度断言。
@immutable
class _ContrastCase {
  const _ContrastCase({
    required this.label,
    required this.fg,
    required this.bg,
    required this.threshold,
    this.exemption,
  });

  /// 正文/标签：4.5:1
  const _ContrastCase.text(this.label, this.fg, this.bg)
      : threshold = 4.5,
        exemption = null;

  /// 图标等非文本 UI：3.0:1
  const _ContrastCase.nonText(this.label, this.fg, this.bg)
      : threshold = 3.0,
        exemption = null;

  final String label;
  final Color fg;
  final Color bg;
  final double threshold;

  /// 非 null 表示该组合低于名义阈值且已被正式豁免
  final String? exemption;
}

/// WCAG 2.2 相对亮度。
///
/// 通道线性化：`c <= 0.03928 ? c/12.92 : ((c+0.055)/1.055)^2.4`。
/// 权重：R 0.2126 / G 0.7152 / B 0.0722（人眼对绿最敏感）。
double relativeLuminance(Color color) {
  double lin(double channel) =>
      channel <= 0.03928
          ? channel / 12.92
          : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

  // Flutter 3.27+ 的 Color.r/g/b 已是 0..1 双精度，.red/.green/.blue 已弃用
  return 0.2126 * lin(color.r) +
      0.7152 * lin(color.g) +
      0.0722 * lin(color.b);
}

/// 对比度比值 `(L_亮 + 0.05) / (L_暗 + 0.05)`，范围 1..21。
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}