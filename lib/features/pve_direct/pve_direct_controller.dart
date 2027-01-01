/// PVE 直连表单的**纯逻辑层**：值快照、校验、提交计划拼装。
///
/// 归一化规则（`normalizePveForm` / `parsePort` / `PortParse`）已按 G8 拆到
/// 同目录的 `pve_direct_normalize.dart`，本文件 re-export 它——历史上这些符号
/// 都在这里，调用点与用例按那个入口 import，保持单入口不变。
///
/// 为什么这些函数不写在页面里（G8 + 可测性）：TC-057~062 是**纯逻辑**用例，
/// 它们不该为了验一条「`https://h:8006/a/b ` 会被切成 `h` + 端口 8006」去建
/// `ProviderContainer`、挂 widget、等一帧。抽成纯函数后，那 6 条用例是
/// 毫秒级的 `expect`，而页面只负责「把返回值摆到屏幕上」。
///
/// 本文件**不认识 Flutter**（只 import 纯 Dart 的 domain 服务），
/// 于是它也能被将来的命令行 / 集成测试直接复用。
library;

import '../../core/strings/vv_strings.dart';
import 'pve_direct_normalize.dart';

// 归一化相关的符号（`normalizePveForm` / `parsePort` / `PortParse`）历史上一
// 直在本文件里，调用点与用例都按那个入口 import。改成一个文件后 re-export，
// 免得每个 import 点都要写两行。
export 'pve_direct_normalize.dart';

/// PVE API 默认端口（02-ux §4.2：端口空 → 落 8006）。
const int kDefaultPvePort = 8006;

/// 表单 8 个文本字段 + 1 个开关的**值快照**。
///
/// 用不可变值对象而不是直接读 `TextEditingController`：提交时要把归一化结果
/// 「回写」到控制器，若校验与回写各自去读控制器，两次读取之间用户可能改了一
/// 个字，于是「校验的是 A、写回的是 B」。快照让这两步作用在同一份数据上。
class PveFormValues {
  const PveFormValues({
    this.host = '',
    this.port = '',
    this.tlsPort = '',
    this.useTls = true,
    this.username = '',
    this.password = '',
    this.node = '',
    this.vmid = '',
    this.proxy = '',
  });

  final String host;
  final String port;
  final String tlsPort;
  final bool useTls;
  final String username;
  final String password;
  final String node;
  final String vmid;
  final String proxy;

  /// 归一化 + 校验之后的**可提交**形态。
  PveFormValues copyWith({
    String? host,
    String? port,
    String? tlsPort,
    bool? useTls,
    String? username,
    String? password,
    String? node,
    String? vmid,
    String? proxy,
  }) => PveFormValues(
    host: host ?? this.host,
    port: port ?? this.port,
    tlsPort: tlsPort ?? this.tlsPort,
    useTls: useTls ?? this.useTls,
    username: username ?? this.username,
    password: password ?? this.password,
    node: node ?? this.node,
    vmid: vmid ?? this.vmid,
    proxy: proxy ?? this.proxy,
  );

  /// 全部文本字段，**顺序固定**（用于「401 后输入逐字保留」与「回写只改
  /// 归一化字段」这两类断言；顺序变了那些断言仍在比同一批字段，不会假绿）。
  List<String> get texts => [
    host,
    port,
    tlsPort,
    username,
    password,
    node,
    vmid,
    proxy,
  ];

  @override
  String toString() => 'PveFormValues(host=$host, port=$port, vmid=$vmid)';
}

/// 一次提交的解析结果：**回写值** + 逐字段错误。
///
/// 「回写值」与「错误」同时给出，是因为 02-ux §4.2 要求归一化在**提交时**做并
/// 回写：即使校验没过（例如端口超范围），地址栏里那串 `https://h:8006/a/b`
/// 也应该已经被切成 `h` + `8006`——用户看到的错因才和他看到的字段对得上。
class PveSubmitPlan {
  const PveSubmitPlan({required this.values, required this.errors});

  /// 归一化后的值（无论是否通过校验，都应当回写到控制器）。
  final PveFormValues values;

  /// 字段名 → 错误文案。空 map 表示通过。
  final Map<String, String> errors;

  bool get ok => errors.isEmpty;

  @override
  String toString() => 'PveSubmitPlan(ok=$ok, errors=${errors.keys})';
}

/// 按 02-ux §4.2 校验。**只返回错误文案，不改值**——值由
/// [normalizePveForm] 负责，两者分开是为了让「归一化了但校验没过」这种
/// 中间态可以被单独断言。
///
/// 错误码与 §6 的对应关系：
/// - 密码空 → [kErrPasswordRequired]（TC-061）。密码不是「可选」字段：
///   没有它连登录都发不出去，让用户等一个 401 再回来说「密码不对」更差。
/// - 端口空 → 不报错（落默认 8006，见 [planSubmit]）；
/// - 端口 `0` / 非数字 / `>65535` → `port_range`（TC-059）；
/// - `port` 与 `tlsPort` 都空 → `need_port`（TC-060）；
/// - `vmid` 空或 0 → `vmid`（TC-062）。
Map<String, String> validatePveForm(PveFormValues v) {
  final errors = <String, String>{};

  if (v.host.isEmpty) {
    errors['host'] = kErrHostRequired;
  }
  if (v.password.isEmpty) {
    errors['password'] = kErrPasswordRequired;
  }
  if (v.username.isEmpty) {
    errors['username'] = kErrUsernameRequired;
  }
  if (v.node.isEmpty) {
    errors['node'] = kErrNodeRequired;
  }

  // 端口：空 → 允许（落默认）；非空则必须落在 1..65535。
  final port = v.port.trim();
  if (port.isNotEmpty && parsePort(port) != PortParse.ok) {
    errors['port'] = kErrPortRange;
  }
  final tlsPort = v.tlsPort.trim();
  if (tlsPort.isNotEmpty && parsePort(tlsPort) != PortParse.ok) {
    errors['tlsPort'] = kErrPortRange;
  }
  // 两者都空才是「缺端口」；只要写了一个，另一个可以留空。
  final noPortAtAll = port.isEmpty && tlsPort.isEmpty;
  if (noPortAtAll) errors.putIfAbsent('port', () => kErrNeedPort);

  final vmid = int.tryParse(v.vmid);
  if (v.vmid.isEmpty || vmid == null || vmid <= 0) {
    errors['vmid'] = kErrVmid;
  }

  return errors;
}

/// 解析一个端口框。[PortParse.empty] 只在**空串**时返回。
///
/// `'80a'` / `'-1'` / `'0'` / `'65536'` 一律 [PortParse.invalid]：
/// 用 `int.tryParse` 而不是正则，因为 `int.tryParse(' 80')` 会吃掉空格、
/// `int.tryParse('0x50')` 会返回 null——两种边界都与「用户看到的字符串」一致。
PortParse parsePort(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return PortParse.empty;
  final n = int.tryParse(s);
  if (n == null || n < 1 || n > 65535) return PortParse.invalid;
  return PortParse.ok;
}

/// 一次提交的完整计划（归一化 + 校验），供控制器与测试共用。
///
/// 两条规则在这里交汇，顺序是关键（见下方 `errors` 的注释）：
/// - TC-059「空端口落默认 8006」：`values.port` 被填成 `'8006'` 并**回写**，
///   输入框里因此显示 8006，而不是留空让用户猜；
/// - TC-060「两个端口都空 → `k_err_need_port`」：错误照报。
PveSubmitPlan planSubmit(PveFormValues raw) {
  final normalized = normalizePveForm(raw);
  // 校验先跑**归一化后的原值**，再补默认端口——顺序不能反。
  //
  // 反了的话「两个端口都空」会因为已经补上 8006 而变成合法，TC-060 要求的
  // `k_err_need_port` 永远出不来。而 02-ux §4.2 的「端口空 → 8006」说的是
  // **回写的值**，不是「校验放行」：两者同时成立的方式就是这里——
  // 错误照报，值也照样回写成 8006，用户下次进来看到的就是默认端口。
  final errors = validatePveForm(normalized);
  final bothEmpty =
      normalized.port.trim().isEmpty && normalized.tlsPort.trim().isEmpty;
  final values = bothEmpty
      ? normalized.copyWith(port: '$kDefaultPvePort')
      : normalized;
  return PveSubmitPlan(values: values, errors: errors);
}

