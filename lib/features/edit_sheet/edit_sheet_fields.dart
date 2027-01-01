/// 编辑弹层的**正文**：名称 / 端点字段 / PVE 只读区 / 保存失败提示。
///
/// 从 `edit_sheet.dart` 拆出（G8：新文件 ≤250 行）：那边是弹层外壳（高度、
/// 键盘偏移、头部取消/保存、丢弃确认、写库），本文件是「字段怎么摆」。
///
/// 依赖通过 [EditSheetFields.controllers] 这份显式清单传入，而不是 5 个
/// `TextEditingController` 位置参数——它们类型全同，顺序写反不会报错。
library;

import 'package:flutter/material.dart';

import '../../core/strings/vv_strings.dart';
import '../../core/theme/keys.dart';
import '../../core/theme/vv_metrics.dart';
import '../../core/theme/vv_text_styles.dart';

/// 弹层里的 5 个控制器（名称 / 主机 / 端口 / TLS 端口 / 代理）。
class EditFieldControllers {
  const EditFieldControllers({
    required this.title,
    required this.host,
    required this.port,
    required this.tlsPort,
    required this.proxy,
  });

  final TextEditingController title;
  final TextEditingController host;
  final TextEditingController port;
  final TextEditingController tlsPort;
  final TextEditingController proxy;
}

/// 正文。
class EditSheetFields extends StatelessWidget {
  const EditSheetFields({
    super.key,
    required this.controllers,
    required this.errors,
    required this.enabled,
    required this.readonlyTarget,
    required this.bottomInset,
    required this.onChanged,
    this.saveError,
  });

  final EditFieldControllers controllers;
  final Map<String, String> errors;

  /// 保存中：全部字段禁用。
  final bool enabled;

  /// PVE 目标只读（只可改名，见 `k_hint_pve_readonly`）。
  final bool readonlyTarget;

  final double bottomInset;
  final VoidCallback onChanged;

  /// 写库失败文案（`k_err_save`）；null = 无。
  final String? saveError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 6, 20, 24 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field(
            context,
            key: Keys.sheetFieldTitle,
            label: '名称',
            controller: controllers.title,
          ),
          const SizedBox(height: VVSpace.s4),
          if (readonlyTarget) ...[
            FieldReadonly(
              key: const ValueKey<String>(Keys.sheetPveReadonly),
              rows: {
                'PVE 地址': controllers.host.text,
                'API 端口': controllers.port.text,
                'TLS 端口': controllers.tlsPort.text,
                'SPICE 代理': controllers.proxy.text,
              },
            ),
            const SizedBox(height: VVSpace.s2),
            Text(
              kHintPveReadonly,
              key: const ValueKey<String>(Keys.hintPveReadonly),
              style: VVTextStyles.caption.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            _field(
              context,
              key: Keys.formFieldHost,
              label: '主机地址',
              controller: controllers.host,
              error: errors['host'],
            ),
            _field(
              context,
              key: Keys.formFieldPort,
              label: '端口',
              controller: controllers.port,
              error: errors['port'],
              numeric: true,
            ),
            _field(
              context,
              key: Keys.formFieldTlsPort,
              label: 'SPICE TLS 端口（可留空）',
              controller: controllers.tlsPort,
              error: errors['tlsPort'],
              numeric: true,
            ),
            _field(
              context,
              key: Keys.formFieldProxy,
              label: 'SPICE 代理地址（可留空）',
              controller: controllers.proxy,
            ),
          ],
          if (saveError != null) ...[
            const SizedBox(height: VVSpace.s3),
            Text(
              saveError!,
              key: const ValueKey<String>(Keys.sheetError),
              style: VVTextStyles.caption.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget _field(
    BuildContext context, {
    required String key,
    required String label,
    required TextEditingController controller,
    String? error,
    bool numeric = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: VVSpace.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: VVTextStyles.micro),
          TextField(
            key: ValueKey<String>(key),
            controller: controller,
            enabled: enabled,
            keyboardType: numeric ? TextInputType.number : TextInputType.text,
            onChanged: (_) => onChanged(),
            style: VVTextStyles.input,
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
            ),
          ),
          if (error != null)
            Text(
              error,
              style: VVTextStyles.caption.copyWith(color: scheme.error),
            ),
        ],
      ),
    );
  }
}

/// PVE 目标只读区：标签 + 置灰值。
///
/// 用 `onSurfaceVariant`（设计稿的 text-3 档）而**不是**整体降透明度
/// （02-ux §4.4「只读用 text-3，禁整体降透明度」）：降透明度会让标签一起变淡，
/// 200% 字号与读屏下都更难读。
class FieldReadonly extends StatelessWidget {
  const FieldReadonly({super.key, required this.rows});

  final Map<String, String> rows;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in rows.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: VVSpace.s2),
            child: Row(
              children: [
                SizedBox(
                  width: 84,
                  child: Text(
                    e.key,
                    style: VVTextStyles.micro.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    e.value.isEmpty ? '—' : e.value,
                    style: VVTextStyles.inputMono.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}