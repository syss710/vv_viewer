/// 04-test-plan §4.1 的 **F1 `FakePveApiClient`**：内存桩，实现 domain 端口。
///
/// 与 `pve_error_mapping_test.dart` 的 `MockClient`（F2）分工不同：
/// - F2 测的是「HTTP 状态码 → 9 类 `PveError`」的映射，必须在传输层；
/// - 本桩测的是**编排**（并发去重 / 缓存 / 状态机 / 计时），只需要能
///   「返回一段 `.vv`」和「抛某一类错误」，不该被 TLS、连接池这类东西干扰。
///
/// 时间一律由调用方给出（[PveFakeApi.vvIssuedAt]），本文件**不读系统时间**：
/// 票的剩余量必须是 `FakeClock` 的函数，否则边界用例（余 10.001s）不可复现。
library;

import 'package:vv_viewer/domain/errors/pve_error.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/domain/ports/pve_api.dart';

/// 票据串的 40 位签名（形状正确的假值，不含任何真实凭据）。
const String kFakeSignature = '0123456789abcdef0123456789abcdef01234567';

/// 8 位十六进制时间戳（PVE 用 `sprintf("%08x", epoch_seconds)`）。
String hexTimestamp(DateTime time) =>
    (time.millisecondsSinceEpoch ~/ 1000).toRadixString(16).padLeft(8, '0');

/// 拼一份 PVE 风格的 `.vv`（键值形态，与 `PveTicketApi.extractVv` 同口径）。
String vvFor(DateTime issuedAt, {int vmid = 107, String node = 'pve-01'}) {
  final host = 'pvespiceproxy:${hexTimestamp(issuedAt)}:$vmid:$node:61000::'
      '$kFakeSignature';
  return '[virt-viewer]\n'
      'type=spice\n'
      'title=$node / $vmid\n'
      'host=$host\n'
      'proxy=http://192.168.1.10:3128\n'
      'tls-port=61000\n';
}

/// 内存版 PVE 取票端口。
class PveFakeApi implements PveApi {
  PveFakeApi({this.vvIssuedAt});

  /// 下一次「取票」返回的票据签发时刻。null → 返回一份不含票据的坏响应
  /// （用来构造 `BadResponse('NO_TICKET')`）。
  DateTime? vvIssuedAt;

  /// 网络耗时（TC-042 用它把请求挂住 200ms）。
  Duration delay = Duration.zero;

  /// 置非 null 后每次取票都抛它（TC-044~046 / TC-051）。
  /// 抛过一次就清空，便于「第一次失败、第二次成功」。
  PveError? nextError;

  int fetchCount = 0;
  int loginCount = 0;

  /// 每次成功取票返回的 `.vv` 原文（断言「启动的是新票」时读它）。
  final List<String> fetched = [];

  @override
  Future<PveLogin> login({
    required PveTarget target,
    required String password,
  }) async {
    loginCount++;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final error = nextError;
    if (error != null) throw error;
    return const PveLogin(ticket: 'TESTTICKET_fake', csrfToken: 'csrf');
  }

  @override
  Future<String> fetchFreshVv({
    required PveTarget target,
    required String password,
    String? proxyHost,
  }) async {
    fetchCount++;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    final issuedAt = vvIssuedAt;
    final text = issuedAt == null
        ? '[virt-viewer]\ntype=spice\n'
        : vvFor(issuedAt, vmid: target.vmid, node: target.node);
    fetched.add(text);
    return text;
  }
}
