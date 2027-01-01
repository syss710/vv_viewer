/// `?from=<id>` 预填（02-ux §4.2）。
///
/// 从 `pve_direct_controller.dart` 拆出（G8：单文件 ≤250 行）：那边装的是
/// 「怎么归一化 / 怎么校验」——那是**提交时**的事；本文件装的是「进来时字段
/// 初值是什么、焦点落哪」——那是**首帧**的事。两者的输入完全不同（一个吃表单
/// 值，一个吃连接记录），改动理由也不同（改校验不影响预填）。
///
/// 纯 Dart，零 Flutter 依赖：TC-065 / TC-066 是「填了几项、焦点在哪」的
/// 纯逻辑断言，不该为此建 `ProviderContainer`。
library;

import '../../core/strings/vv_strings.dart';
import 'pve_direct_controller.dart';

/// 预填结果（`?from=<id>`）。
///
/// [focusPassword] 为 true 时首帧焦点落密码框（元数据齐全 ≥5 项），
/// 否则落地址框并显示 [kHintPrefillHost]（旧记录 `pve.host` 为空）。
class PvePrefill {
  const PvePrefill({
    required this.values,
    required this.focusPassword,
    required this.filledCount,
    this.hint,
  });

  final PveFormValues values;
  final bool focusPassword;

  /// 一共填好了几项（host/port/useTls/user/node/vmid）。
  ///
  /// TC-065 要的是「≥5 项」，TC-066 是「≥4 项」；把计数放在这里而不是让测试
  /// 去数 8 个输入框，是因为**「填了几项」是业务事实**（决定焦点与提示），
  /// 而「输入框里有几个非空」是实现细节。
  final int filledCount;

  /// 预填提示文案（[kHintPrefilled] 或 [kHintPrefillHost]）；null = 不提示。
  final String? hint;
}

/// 把一条连接翻译成表单初值（TC-065 / TC-066）。
///
/// [source] 为 null 表示 `from` 指向的 id 不存在（或列表还没到）：此时不预填、
/// 不提示、焦点落地址框——比弹一句「找不到这条连接」更有用，用户本来就想要
/// 一张空表单。
///
/// 判据（02-ux §4.2）：**元数据齐全 ≥5 项且焦点在密码**；
/// `pve.host` 为空则是「旧记录」→ 填其余 ≥4 项 + [kHintPrefillHost] + 焦点在地址。
PvePrefill prefillFrom(PveSource? source) {
  if (source == null) {
    return const PvePrefill(
      values: PveFormValues(),
      focusPassword: false,
      filledCount: 0,
    );
  }

  final values = PveFormValues(
    host: source.host,
    port: source.port > 0 ? '${source.port}' : '',
    useTls: source.useTls,
    username: source.username,
    node: source.node,
    vmid: source.vmid > 0 ? '${source.vmid}' : '',
  );

  final filled = [
    values.host,
    values.port,
    values.username,
    values.node,
    values.vmid,
  ].where((e) => e.isNotEmpty).length;

  final hostMissing = values.host.isEmpty;
  return PvePrefill(
    values: values,
    focusPassword: !hostMissing,
    filledCount: filled,
    hint: hostMissing ? kHintPrefillHost : kHintPrefilled,
  );
}

/// 预填的数据源（从 [Connection] 抽出的最小面）。
///
/// 不直接吃 `Connection`：本文件要保持纯 Dart、且不依赖「是不是 pve 来源」
/// 这类判断——那是调用方（页面）的事。三个必需字段之外都可缺省。
class PveSource {
  const PveSource({
    required this.host,
    required this.port,
    required this.useTls,
    required this.username,
    required this.node,
    required this.vmid,
  });

  final String host;
  final int port;
  final bool useTls;
  final String username;
  final String node;
  final int vmid;
}
