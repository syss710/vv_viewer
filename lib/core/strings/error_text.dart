/// 02-ux §6「错误 key → 文案 → 动作」的**唯一**映射实现。
///
/// 为什么需要它：§6 那张表有 10 行，文案要出现在三个地方——直连表单的错误条、
/// 编辑弹层的就地错误、详情页的连接失败条。若三处各写一份字面量，改一次文案
/// 就要改三处，而漏改的那一处**不会报错**（它只是一句不太一样的话）。
///
/// 分工：
/// - `vv_strings.dart`：纯字符串常量（零 import，纯 Dart 单测直接用）；
/// - 本文件：`ErrorEntry` 与「协议码 → 条目」的翻译，含占位替换；
/// - `Keys.errorKey(code)`：渲染时的 widget key（`k_err_<code>`），
///   于是「哪一类错误」在 widget 树上可定位，不必去读文案（A7）。
///
/// **只做映射，不读 `PveError` 类型**：错误层（domain）不带中文，UI 层不带
/// 分支逻辑；这条边界让 `pve_error.dart` 可以保持纯 Dart。
library;

import 'package:flutter/foundation.dart' show immutable;

import 'vv_strings.dart';

/// 02-ux §6 错误码的**标识符常量**（字符串值即 `k_err_<code>` 的后半段）。
///
/// 为什么用常量而不是就地写字面量：这 8 个码要出现在三处——映射表的
/// `switch` 分支、`ErrorEntry.code`、以及测试断言（A7）。三处各写一遍，
/// 打错一个字不会报错，只会让某一类错误静默落到 `generic`；写成常量后
/// 拼错就是编译错误。
abstract final class Code {
  /// SPICE 层 401 invalid ticket。
  static const ticket401 = 'ticket_401';

  /// `access/ticket` 401（用户名或密码不对）。
  static const login401 = '账号';

  /// `/spiceproxy` 401（登录态过期）。
  static const session401 = 'session_401';

  static const timeout = 'timeout';
  static const tlsHandshake = 'tls_handshake';
  static const selfsigned = 'selfsigned';
  static const unreachable = 'unreachable';
  static const portRange = 'port_range';
  static const vvParse = 'vv_parse';

  /// 兜底：带原始码，允许复制诊断。
  static const generic = 'generic';

  /// §6 的 8 类（`generic` 之外的 8 个场景码）。测试用它断言「一条不漏」。
  static const all = <String>[
    ticket401,
    login401,
    session401,
    timeout,
    tlsHandshake,
    selfsigned,
    unreachable,
    portRange,
  ];
}

/// 一条错误的可渲染形态：文案 + 机器码 + 可选动作。
@immutable
class ErrorEntry {
  const ErrorEntry({required this.code, required this.message, this.action});

  /// 机器码，与 02-ux §6 的 key 后半段一致（`ticket_401` / `session_401` …）。
  final String code;

  /// 用户可见文案（占位已替换）。
  final String message;

  /// 动作按钮文案；null = 无动作（如端口范围，就地修正即可）。
  final String? action;

  /// 渲染用的 widget key（`k_err_<code>`）。
  String get key => 'k_err_$code';

  @override
  String toString() => 'ErrorEntry($code)';
}

/// 稳定码 → [ErrorEntry]。
///
/// 分类依据 02-ux §6 的「触发」列，也就是**按错误发生的环节**分，不按异常类型
/// 分：票据失效在 SPICE 层与 `/spiceproxy` 层都可能是 401，那一层区分由
/// `PveTicketApi` 抛出时已完成，本表只回答「拿到码之后说什么」。
abstract final class ErrorText {
  /// 8 类映射。未识别的码落到 `generic`（带原始码，供复制诊断）。
  ///
  /// [user] / [host] / [port] 是可选上下文：缺省时用中性词，**绝不**把空值
  /// 拼成「连不上 :」——那比少一个字段更糟，用户会以为地址栏是空的。
  static ErrorEntry of(String code, {String? user, String? host, int? port}) {
    final where = (host == null || host.isEmpty) ? 'PVE' : host;
    final p = (port == null || port <= 0) ? '端口' : '$port';
    return switch (code) {
      // SPICE 层 401 invalid ticket → 重取一张。
      Code.ticket401 => const ErrorEntry(
        code: Code.ticket401,
        message: kErrTicket401,
        action: '重新获取票据并连接',
      ),
      // access/ticket 401 → 改密码。
      Code.login401 => ErrorEntry(
        code: Code.login401,
        message: (user == null || user.isEmpty)
            ? kErrLogin401
            : '$kErrLogin401(当前 $user)。',
        action: '编辑密码',
      ),
      // /spiceproxy 401 → 重新登录。
      Code.session401 => const ErrorEntry(
        code: Code.session401,
        message: kErrSession401,
        action: '重新登录并连接',
      ),
      Code.timeout => ErrorEntry(
        code: Code.timeout,
        message: kErrTimeout(p),
        action: '重试',
      ),
      Code.tlsHandshake => const ErrorEntry(
        code: Code.tlsHandshake,
        message: kErrTlsHandshake,
        action: '重试',
      ),
      Code.selfsigned => const ErrorEntry(
        code: Code.selfsigned,
        message: kErrSelfsigned,
        action: '重试',
      ),
      Code.unreachable => ErrorEntry(
        code: Code.unreachable,
        message: kErrUnreachable(where, p),
        action: '重试',
      ),
      // 端口范围：就地修正，不给动作（点一下修不好一个错端口）。
      Code.portRange => const ErrorEntry(
        code: Code.portRange,
        message: kErrPortRange,
      ),
      Code.vvParse => const ErrorEntry(
        code: Code.vvParse,
        message: '这个 .vv 里没有可用的连接信息(缺 host)。',
        action: '重新选择文件',
      ),
      _ => ErrorEntry(
        code: Code.generic,
        message: kErrGeneric(code),
        action: '重试',
      ),
    };
  }

  /// `PveError.code` → 02-ux §6 的展示码。
  ///
  /// 这一步**必须存在**：domain 侧用稳定机器码（`PVE_INVALID_CREDENTIALS`），
  /// §6 用场景码（`ticket_401` / `session_401`）。两者不是一一对应——票据失效既可能是 SPICE
  /// 层也可能是 proxy 层——所以翻译放在 UI 边界，domain 不变。
  static String codeOfPve(String pveCode) => switch (pveCode) {
    'PVE_INVALID_CREDENTIALS' => Code.login401,
    'PVE_TICKET_EXPIRED' => Code.session401,
    'PVE_NETWORK_UNREACHABLE' => Code.unreachable,
    'PVE_TIMEOUT' => Code.timeout,
    'PVE_TLS_HANDSHAKE' => Code.tlsHandshake,
    'PVE_CERT_UNTRUSTED' => Code.selfsigned,
    _ => Code.generic,
  };

  /// 便捷入口：直接把 `PveError.code` 翻成条目。
  static ErrorEntry ofPve(
    String pveCode, {
    String? user,
    String? host,
    int? port,
  }) => of(codeOfPve(pveCode), user: user, host: host, port: port);
}