/// 直连表单的**排版层**：三个分组 + 高级折叠区的字段摆位。
///
/// 为什么从 `pve_direct_page.dart` 拆出（G8：新文件 ≤250 行）：那边装的是
/// 状态所有权（8 个控制器 + 8 个焦点节点）、提交编排（归一化回写 / 错误分流 /
/// 导航）与返回丢弃确认；本文件只回答「哪个字段摆在哪、标签写什么」。
/// 两者改动理由不同：加一个字段动本文件，改校验或导航只动那个。
///
/// 数据靠 [PveDirectFormHost] 这个**窄接口**传进来（声明在同目录的
/// `pve_direct_field_host.dart`，本文件 re-export 它）。
library;

import 'package:flutter/material.dart';

import '../../../core/strings/vv_strings.dart';
import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../../../design_system/widgets/field_group.dart';
import 'pve_direct_field_host.dart';

// 本文件的所有消费者（页面、`pve_form_handles.dart`）都只需要「排版层」这一个
// 入口，宿主接口跟着一起 export，免得每个调用点写两条 import。
export 'pve_direct_field_host.dart';

/// 三个分组 + 高级折叠区。
class PveDirectSections extends StatelessWidget {
  const PveDirectSections({super.key, required this.host});

  final PveDirectFormHost host;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _groupTarget(context),
        const SizedBox(height: VVSpace.s4),
        _groupAuth(),
        const SizedBox(height: VVSpace.s4),
        _groupVm(),
        const SizedBox(height: VVSpace.s3),
        _advanced(context),
        const SizedBox(height: VVSpace.s7),
      ],
    );
  }

  /// 目标分组：地址 / API 端口 / TLS 端口 / HTTPS。
  Widget _groupTarget(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FieldGroup(
      keyValue: const ValueKey<String>(Keys.formGroupTarget),
      children: [
        Field(
          key: const ValueKey<String>(Keys.formFieldHost),
          label: 'PVE 地址',
          hintText: '192.168.1.10 或 pve.example.com',
          controller: host.host,
          focusNode: host.hostFocus,
          enabled: !host.submitting,
          keyboardType: TextInputType.url,
          errorText: host.errors['host'],
          onChanged: (_) => host.markDirty(),
        ),
        Field(
          key: const ValueKey<String>(Keys.formFieldPort),
          label: 'API 端口',
          hintText: '8006',
          controller: host.port,
          focusNode: host.portFocus,
          enabled: !host.submitting,
          mono: true,
          keyboardType: TextInputType.number,
          errorText: host.errors['port'],
          onChanged: (_) => host.markDirty(),
        ),
        Field(
          key: const ValueKey<String>(Keys.formFieldTlsPort),
          label: 'SPICE TLS 端口（可留空）',
          controller: host.tlsPort,
          focusNode: host.tlsPortFocus,
          enabled: !host.submitting,
          mono: true,
          keyboardType: TextInputType.number,
          errorText: host.errors['tlsPort'],
          onChanged: (_) => host.markDirty(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: VVSpace.s2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('HTTPS', style: VVTextStyles.bodyStrong),
                  ),
                  Switch(
                    key: const ValueKey<String>(Keys.formSwitchTls),
                    value: host.useTls,
                    onChanged: host.submitting ? null : host.toggleTls,
                  ),
                ],
              ),
              // 关掉 HTTPS 必须当场说清明文（TC-071）：用户看不到这一句时，
              // 「省掉一个 TLS 端口」和「密码明文过网」在界面上长得一样。
              if (!host.useTls)
                Padding(
                  padding: const EdgeInsets.only(top: VVSpace.s1),
                  child: Text(
                    '已关闭 HTTPS：密码与票据会以明文经过网络。',
                    key: const ValueKey<String>(Keys.formTlsHint),
                    style: VVTextStyles.caption.copyWith(color: scheme.error),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// 认证分组：用户名 / 密码（默认掩码，可切换）。
  Widget _groupAuth() {
    return FieldGroup(
      keyValue: const ValueKey<String>(Keys.formGroupAuth),
      children: [
        Field(
          key: const ValueKey<String>(Keys.formFieldUsername),
          label: '用户名',
          hintText: 'root@pam',
          controller: host.username,
          focusNode: host.usernameFocus,
          enabled: !host.submitting,
          errorText: host.errors['username'],
          onChanged: (_) => host.markDirty(),
        ),
        Field(
          key: const ValueKey<String>(Keys.formFieldPassword),
          label: '密码',
          controller: host.password,
          focusNode: host.passwordFocus,
          enabled: !host.submitting,
          obscure: !host.showPassword,
          errorText: host.errors['password'],
          onChanged: (_) => host.markDirty(),
          // 眼睛钮独立 key：TC-091 要断言「点它之后文字变了」，
          // 定位输入框本身拿不到可点的目标。
          suffix: IconButton(
            key: const ValueKey<String>(Keys.btnTogglePassword),
            icon: Icon(
              host.showPassword ? Icons.visibility_off : Icons.visibility,
              size: 16,
            ),
            splashRadius: 20,
            onPressed: host.togglePassword,
          ),
        ),
      ],
    );
  }

  /// 虚拟机组：节点 / VMID。
  Widget _groupVm() {
    return FieldGroup(
      keyValue: const ValueKey<String>(Keys.formGroupVm),
      children: [
        Field(
          key: const ValueKey<String>(Keys.formFieldNode),
          label: '节点',
          hintText: 'pve',
          controller: host.node,
          focusNode: host.nodeFocus,
          enabled: !host.submitting,
          errorText: host.errors['node'],
          onChanged: (_) => host.markDirty(),
        ),
        Field(
          key: const ValueKey<String>(Keys.formFieldVmid),
          label: 'VM ID',
          hintText: '107',
          controller: host.vmid,
          focusNode: host.vmidFocus,
          enabled: !host.submitting,
          mono: true,
          keyboardType: TextInputType.number,
          errorText: host.errors['vmid'],
          onChanged: (_) => host.markDirty(),
        ),
      ],
    );
  }

  /// 高级折叠区（代理地址）。默认收起：代理只在默认路由不通时才需要。
  Widget _advanced(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const ValueKey<String>(Keys.formAdvancedToggle),
            onPressed: host.toggleAdvanced,
            child: Text(host.advanced ? '收起高级选项' : '高级选项'),
          ),
        ),
        if (host.advanced)
          FieldGroup(
            keyValue: const ValueKey<String>(Keys.formAdvanced),
            children: [
              Field(
                key: const ValueKey<String>(Keys.formFieldProxy),
                label: 'SPICE 代理地址（可留空）',
                hintText: '留空则用上面的 PVE 地址',
                controller: host.proxy,
                enabled: !host.submitting,
                onChanged: (_) => host.markDirty(),
              ),
            ],
          ),
      ],
    );
  }
}

/// 上下文里没用到但保留的常量引用校验（`kHintPrefillHost` 等由页面负责渲染）。
///
/// 放在末尾而不是删掉：本文件是 §6 文案的唯一渲染处，`analyzer` 会对未使用的
/// import 报 info——用一次显式引用把「这些常量属于本文件」记下来。
const List<String> kPveFormTexts = [kHintPrefilled, kHintPrefillHost];