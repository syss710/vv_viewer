/// 错误文案表的**常量视图**（02-ux §6 / A7）。
///
/// 为什么单独一个文件：`test/` 里对 8 类错误的断言要写成
/// `find.text(VvKeys.kErrLogin401)` 之外的 **key 断言 + 常量比对**
/// （G4 禁 `find.text`），于是常量必须能从一个不依赖 `package:flutter`
/// 的地方 import——纯 Dart 单测（TC-057~062）不该为了取一句文案去拖 flutter。
///
/// 与 `vv_text.dart` 的分工：
/// - 本文件：**只有字符串常量**，零 import；
/// - `vv_text.dart`：`ErrorEntry` / `PveErrorText` 这类需要 `@immutable`
///   与占位替换的结构。
///
/// 命名规则：Dart 标识符 lowerCamelCase，**常量名与 02-ux §6 的 key 逐字对应**
/// （`kErrTicket401` ↔ `k_err_ticket_401`）。测试因此可以拿同一个常量同时断言
/// 「文案对了」与「key 对了」，不会出现两处各写一份字符串而漂移。
library;

/// 表单提示行。
const String kHintPrefilled = '已填好上次的目标和用户名，只需输入密码。';
const String kHintPrefillHost = '还需补上 PVE 地址';
const String kHintPveReadonly = '换地址或虚拟机会变成另一台机器，只能改名称。';
const String kDiscard = '丢弃已填内容？';

/// 按钮 / 标题。
const String kTitleNew = '新增连接';
const String kTitleEdit = '编辑连接';
const String kBtnSave = '保存';
const String kCancel = '取消';
const String kBtnFetchConnect = '获取票据并连接';

/// toast。
const String kToastFixFields = '请检查标红的字段';
const String kToastDeleted = '已删除';

/// 保存成功（新增 / 编辑连接，TC-096~100 的收尾反馈）。
const String kToastSaved = '已保存';

/// 删除确认。
const String kDelTitle = '删除这条连接？';
const String kDelBody = '删除后连接配置不可恢复，此操作不可撤销。';
const String kDelCheckbox = '同时删除该虚拟机的 PVE 密码';
const String kDelConfirm = '删除';

/// 表单校验（就地错误）。
const String kErrHostRequired = '请填主机地址';
const String kErrNeedPort = '端口与 TLS 端口至少填一个';
const String kErrVmid = 'VM ID 要大于 0';
const String kErrSave = '保存失败，请重试';

/// 8 类错误（02-ux §6 表格逐条对应），全部以 `k_err_*` 前缀命名。
const String kErrTicket401 = '票据过期了，重新取一张就行。';
const String kErrLogin401 = '用户名或密码不对';
const String kErrSession401 = '登录已过期，需要重新登录 PVE。';
const String kErrTlsHandshake = '加密通道没建起来，多半是 TLS 端口填错。';
const String kErrSelfsigned = '证书是自签的，已默认接受；若仍失败请改用 http。';
const String kErrPortRange = 'API 端口要在 1–65535 之间。';

/// 带占位符的三条：用函数而不是常量，避免调用点自己拼字符串。
String kErrTimeout(Object? port) =>
    '10 秒没响应，PVE 可能关机，或防火墙挡了 $port 端口。';

String kErrUnreachable(Object? host, Object? port) =>
    '连不上 $host:$port，检查地址、Wi-Fi 或 VPN。';

String kErrVvParse(String missing) =>
    '这个 .vv 里没有可用的连接信息(缺 $missing)。';

String kErrGeneric(Object? code) => '连接失败(码 $code)，可复制诊断信息。';

/// aSPICE 降级（Q2-A）。
const String kErrAspiceMissing =
    '这台设备没有可用的内嵌 aSPICE 客户端。可以先装一个外部客户端，再用它打开这台虚拟机。';
const String kBtnUseExternalAspice = '改用外部 aSPICE';
const String kErrStoreUnavailable = '打不开应用商店，请手动搜索安装 aSPICE。';
/// 表单里 §6 没列、但登录必需的三条（空着提交只会换来一个 401）。
/// 句式沿用 §6 的「请填…」，与 `k_err_host_required` 同一档。
const String kErrPasswordRequired = '请填密码';
const String kErrUsernameRequired = '请填用户名';
const String kErrNodeRequired = '请填节点名';

/// 设置弹层（02-ux §4.5，MVP 无入口——文案先定，接入口时不再改字）。
const String kSettingsTitle = '设置';
const String kSettingsClose = '关闭';

/// 凭据计数为 0 时的占位。**不是错误**：没有存过密码是很正常的状态。
const String kCredNone = '还没有保存任何密码';

/// 存储说明：把「凭据在本机 Keystore、连接在本机 prefs、不上云」说清楚。
const String kSettingsStorage = '连接与凭据只存在本机：配置在应用私有目录，密码在系统钥匙串，都不会上传。';
