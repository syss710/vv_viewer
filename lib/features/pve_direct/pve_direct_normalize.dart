/// 直连表单的**归一化规则**：端口解析、host/port 拆分、可提交形态的组装。
///
/// 为什么从 `pve_direct_controller.dart` 拆出（G8：新文件 ≤250 行）：那个文件
/// 现在的定位是「校验 + 提交计划」，而本文件只回答**「用户敲进去的这一串，
/// 规范化之后是什么」**。两者改动理由不同：加一条校验码不动归一化，换一种
/// 可接受的地址写法（比如将来的 `host/node`）不动校验。
///
/// 纯 Dart，零 Flutter 依赖：TC-057~060 是毫秒级的纯 `expect`。
library;

import '../../domain/services/host_normalizer.dart';
import 'pve_direct_controller.dart';

/// 端口框的解析结果。
///
/// 三态是必要的：`''`（落默认）、`invalid`（就地报错）、`ok`（回写整数）。
enum PortParse { empty, invalid, ok }

/// 把 host / port / tlsPort 三个框**归一化到可提交形态**（TC-057 / TC-058）。
///
/// 规则（顺序不可换，02-ux §4.2 + 03-frontend-plan §5.6）：
/// 1. `host` 去首尾空白、去 scheme 前缀、去尾 `/`、小写 —— 由 [normalizeHost]
///    承担（它已处理 `http(s)://` 与任意 `x://` 前缀）；
/// 2. **截到首个 `/`** 再走 [normalizeHost]：路径必须在拆端口**之前**去掉，
///    否则 `h:8006/a/b` 会先被拆成 host=`h` + port=`8006/a/b`；
/// 3. host 里若还带 `:port`，把端口拆出来**回写端口框**（用户粘贴
///    `192.168.1.10:8006` 时不必再去删尾巴），并在端口框**为空**时采用它；
/// 4. `spice://` 显式再兜一次：用户只填 `spice://` 时不能留下半截字符串。
///
/// 「路径截断」放在「拆端口」之前是本函数唯一的顺序陷阱，测试 TC-057 守它。
PveFormValues normalizePveForm(PveFormValues raw) {
  var host = raw.host.trim();
  // 截路径时必须**跳过 scheme 里的 `//`**：`https://h:8006/a/b` 的首个 `/`
  // 属于 `https://`，直接截会得到 `https:`（TC-057 抓到的真 bug）。
  final schemeAt = host.indexOf('://');
  final from = schemeAt >= 0 ? schemeAt + 3 : 0;
  final slash = host.indexOf('/', from);
  if (slash >= 0) host = host.substring(0, slash);
  host = normalizeHost(_stripSpiceScheme(host));

  var port = raw.port.trim();
  final split = _splitPort(host);
  if (split != null) {
    host = split.host;
    if (port.isEmpty) port = split.port.toString();
  }

  return raw.copyWith(
    host: host,
    port: port,
    tlsPort: raw.tlsPort.trim(),
    username: normalizeUsername(raw.username),
    node: raw.node.trim(),
    vmid: raw.vmid.trim(),
    proxy: normalizeHost(raw.proxy),
  );
}

// ---------------------------------------------------------------- 私有辅助 ----

/// 再兜一次 `spice://`（[normalizeHost] 的通用 scheme 正则已覆盖，但用户
/// 只填 `spice://` 时通用正则留下空串、而这里要保证不会留下 `spice:` 半截）。
String _stripSpiceScheme(String s) {
  final lower = s.toLowerCase();
  if (lower.startsWith('spice://')) return s.substring('spice://'.length);
  return s;
}

/// 拆出 `host:port`。IPv6（`::1` / 裸 `a:b:c`）不拆：多冒号不是端口。
({String host, int port})? _splitPort(String host) {
  final i = host.lastIndexOf(':');
  if (i <= 0 || i == host.length - 1) return null;
  // 多个冒号 = IPv6，整串当 host（`normalizeHost` 已去方括号）。
  if (host.indexOf(':') != i) return null;
  final port = int.tryParse(host.substring(i + 1));
  if (port == null || port < 1 || port > 65535) return null;
  return (host: host.substring(0, i), port: port);
}