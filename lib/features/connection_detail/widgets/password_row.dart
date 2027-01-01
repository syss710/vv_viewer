/// 详情页的**会话密码行**：掩码 / 明文切换 + 复制（30s 后清剪贴板）。
///
/// ## 三条硬约束（02-ux §4.3 / 03-frontend-plan §5.7 / S-2 / S-6）
///
/// 1. **默认掩码**，且 `_show` 是**局部 State**：离开页面重进时重新变回掩码，
///    绝不持久化（S-6 / TC-091）。用全局 provider 存它就等于「上次看过就一直
///    明文」，在公共场合是隐私事故。
/// 2. **「复制连接信息」不含密码**：那个动作在 `detail_actions.dart` 里拼文本，
///    本组件只负责「复制密码」这**一个**独立动作。两者共用一条路径是
///    TC-090 会失败的原因。
/// 3. **复制密码 30s 后清空剪贴板**，`dispose` 时也清。剪贴板是全局的、
///    别的应用可读，把密码永久留在那儿等于明文落盘。**清之前先比对内容**：
///    剪贴板里已经换成用户自己复制的东西时不动它（否则 30s 一到就误删）。
///
/// 30s 走**注入的 Clock**（G11：禁 `DateTime.now()`）而不是 `Timer(30s)`：
/// 测试用 `FakeClock.advance(30s)` 精确验证，而 `Timer(30s)` 在 widget 测试里
/// 要靠 `pump(30s)` 硬等，且无法与「用户切后台 30 分钟」这种真实场景对齐。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../core/theme/vv_text_styles.dart';
import '../../../core/theme/vv_theme.dart';
import '../../../design_system/icons/app_icon.dart';
import '../../../domain/ports/credential_store.dart';
import '../../../providers.dart';

/// 剪贴板清除窗口（02-ux §4.3：复制密码 30s 后清空）。
const Duration kPasswordClipboardTtl = Duration(seconds: 30);

/// 会话密码行。密码值为 null 时**整行不渲染**（无密码的连接没有这一行）。
class PasswordRow extends ConsumerStatefulWidget {
  const PasswordRow({
    super.key,
    required this.connectionId,
    required this.hasSessionPassword,
  });

  final String connectionId;

  /// 记录里的缓存位。false 时不必去 Keystore 读，直接不渲染。
  final bool hasSessionPassword;

  @override
  ConsumerState<PasswordRow> createState() => _PasswordRowState();
}

class _PasswordRowState extends ConsumerState<PasswordRow> {
  /// 是否显示明文。**局部、初值 false、不持久化**（S-6）。
  bool _show = false;

  /// 从 Keystore 读到的明文。只在内存里，`dispose` 不清（Flutter 回收即可），
  /// 但不落盘、不进日志。
  String? _password;

  /// 剪贴板过期检查的定时器。
  Timer? _clipboardTimer;

  /// 写入剪贴板的时刻（取自注入的 Clock）。null = 剪贴板里没有我们放的东西。
  DateTime? _copiedAt;

  /// 我们**写进剪贴板的那份内容**（与 [_copiedAt] 成对）。
  ///
  /// 为什么要记下来：`_copiedAt != null` 只说明「我们曾经复制过」，不能说明
  /// 「现在里面还是我们的」——用户复制完密码又去复制了一个地址，剪贴板早就
  /// 不是那份密码了。
  String? _copiedValue;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _clipboardTimer?.cancel();
    // 离开页面即清（TC-092 后半句）：用户已经走了，密码不该继续留在剪贴板。
    _clearClipboardIfOurs();
    super.dispose();
  }

  Future<void> _load() async {
    if (!widget.hasSessionPassword) return;
    final value = await ref
        .read(credentialStoreProvider)
        .load(CredentialStore.sessionPasswordKey(widget.connectionId));
    if (!mounted) return;
    setState(() => _password = value);
  }

  /// 复制密码并启动 30s 清理。
  ///
  /// 用 `Timer.periodic` 每秒比对注入时钟而不是 `Timer(30s)`：这样
  /// `FakeClock.advance(30s)` 就能直接触发清理（测试里不需要真的等 30 秒）。
  Future<void> _copy() async {
    final value = _password;
    if (value == null) return;
    await Clipboard.setData(ClipboardData(text: value));
    _copiedValue = value;
    _copiedAt = ref.read(clockProvider).now();

    _clipboardTimer?.cancel();
    _clipboardTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final at = _copiedAt;
      if (at == null) return;
      final now = ref.read(clockProvider).now();
      if (now.difference(at) >= kPasswordClipboardTtl) {
        _clearClipboardIfOurs();
      }
    });
  }

  /// 清空剪贴板——**只在内容仍是我们放进去的那份**时清。
  ///
  /// 判据是「**读回来的内容** == 我们写进去的那份」，而不是「`_copiedAt`
  /// 非空」。后者只证明我们复制过：用户复制完密码又去复制了一个地址或验证码，
  /// 30s 一到我们就会把**他自己**的内容抹掉——那与隐私无关，纯粹是弄坏了
  /// 用户刚复制的东西。
  ///
  /// 读不到剪贴板（平台不支持 / 读接口报错）时**不清**：不知道里面是什么的
  /// 时候，留着比误删好。
  ///
  /// 本方法在 `dispose` 里也会被调用（不能 await），所以它是 `Future<void>`
  /// 而不是 `void`：调用点不 await 是允许的，读写失败没有可补救的动作。
  Future<void> _clearClipboardIfOurs() async {
    final at = _copiedAt;
    if (at == null) return;
    final ours = _copiedValue;
    _copiedAt = null;
    _copiedValue = null;
    _clipboardTimer?.cancel();
    _clipboardTimer = null;
    if (ours == null) return;

    final String? current;
    try {
      current = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      return;
    }
    if (current != ours) return;
    await Clipboard.setData(const ClipboardData(text: ''));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.hasSessionPassword || _password == null) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;

    return Container(
      constraints: const BoxConstraints(minHeight: VVSize.infoRowMinHeight),
      padding: const EdgeInsetsDirectional.only(start: 15, end: 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant, width: VVBorder.width),
        ),
      ),
      child: Row(
        children: [
          Text(
            '会话密码',
            style: VVTextStyles.caption.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: VVSpace.s3),
          Expanded(
            child: _show
                ? Text(
                    _password!,
                    style: VVTextStyles.monoS,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                // 掩码用 key 定位（TC-091）：断言「这个 key 在」比断言
                // 「文字是 8 个圆点」稳，且不依赖具体几个点。
                : Text(
                    '••••••••',
                    key: const ValueKey<String>(Keys.passwordMasked),
                    style: VVTextStyles.monoS.copyWith(letterSpacing: 1.5),
                  ),
          ),
          _IconAction(
            actionKey: const ValueKey<String>(Keys.btnTogglePassword),
            icon: _show ? AppIconName.eyeOff : AppIconName.eye,
            // 语义随状态变：读屏用户听到的是「隐藏密码」还是「显示密码」，
            // 而不是一个永远叫「眼睛」的按钮。
            label: _show ? '隐藏密码' : '显示密码',
            onTap: () => setState(() => _show = !_show),
          ),
          _IconAction(
            actionKey: ValueKey<String>(Keys.copyKey('password')),
            icon: AppIconName.copy,
            label: '复制密码',
            onTap: _copy,
          ),
        ],
      ),
    );
  }
}

/// 行内图标动作：视觉 30、**热区 48**（与圆钮同一规则，§5.1）。
///
/// 不用 `IconButton`：它的 `padding` 与 `constraints` 在不同 Flutter 版本
/// 会对不齐，而这里要的是「30 的圆 + 9 的透明外圈」这个确定的几何。
class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Key actionKey;
  final AppIconName icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        key: actionKey,
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: VVSize.connGoHit,
          height: VVSize.connGoHit,
          child: Center(
            child: AppIcon(icon, size: 15, color: context.vvColors.text3),
          ),
        ),
      ),
    );
  }
}