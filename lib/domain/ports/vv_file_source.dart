/// `.vv` 文件读取端口（domain 定义，data 实现）。
///
/// 纯 Dart，禁止 import flutter/io（G7 / L2）。本文件只描述「把外部给的
/// 位置读成文本」，`File`、`ContentResolver`、权限申请都在实现层。
///
/// **为什么需要这个端口**：PR3 的 `DeepLinkResolver` 要把外部跳转链接
/// （`content://…` / `file://…`）读成 `.vv` 文本再解析成连接。它属于
/// `lib/features/`（G7 / L1 禁止 import `data/`、`services/`），
/// 所以读取能力必须先有 domain 接口，测试才能注入 Fake 覆盖失败分支（TC-109）。
///
/// **实现方（PR3 W4.2 安排，本 PR 不实现）**：
/// - `lib/data/session/platform_vv_file_source.dart`（拟命名）
///   - `file://` 与裸路径：`dart:io` 的 `File(path).readAsString()`
///   - `content://`：先经 `SpiceChannel.resolveContentUri`（Android
///     `ContentResolver` 拿真实路径，通道方法已存在 → 零 Kotlin 改动），
///     再按文件读；解析不到路径时抛 [VvSourceUnavailableException]
/// - 测试替身：`test/helpers` 下的 `FakeVvFileSource`，用
///   [VvSourceUnavailableException] 触发 TC-109 的读取失败分支
///
/// **与 `SessionLauncher` 的边界**：本端口只「读」，不启动；启动走
/// [SessionLauncher.launchSessionWithFile]。两者分开是因为读取失败要出
/// 「文件读不了」的提示，启动失败要出「客户端起不来」的提示，混在一起
/// 会让错误文案无法区分。
library;

/// `.vv` 来源不可用（不存在 / 无权限 / content URI 解析失败 / 编码非法）。
///
/// 定为受检语义的**单一**异常类型而不是让实现各抛各的（`FileSystemException`
/// 在 domain 层不可见）：页面只需 catch [VvSourceUnavailableException]
/// 一种，就能统一渲染错误提示，不必认识平台异常。
class VvSourceUnavailableException implements Exception {
  /// 机器可读的失败码，供 UI 映射文案（不含路径等敏感信息）。
  ///
  /// 取值：`not_found` / `permission_denied` / `unresolvable_uri` /
  /// `read_failed` / `empty` / `too_large`。
  final String code;

  /// 给日志与兜底文案用的说明。**禁止拼接真实路径**——导入路径可能含
  /// 用户名等隐私；需要定位时用 [code] 与调用点的日志 tag。
  final String message;

  const VvSourceUnavailableException(this.code, [this.message = '']);

  @override
  String toString() =>
      'VvSourceUnavailableException($code${message.isEmpty ? '' : ': $message'})';
}

/// `.vv` 内容读取端口。
abstract class VvFileSource {
  /// 读取上限（字节）。`.vv` 正常不超过几 KB，超过即视为异常输入，
  /// 避免外部恶意投递的超大文件把内存打满。
  static const int maxBytes = 1024 * 1024;

  /// 把 [uri] 指向的内容读成字符串。
  ///
  /// 支持 `content://`、`file://` 与裸文件路径三种形态；
  /// 任何失败（不存在、无权限、解析不到真实路径、非 UTF-8、超限）
  /// 都抛 [VvSourceUnavailableException]，**不抛平台原始异常**。
  ///
  /// **不在这里剥密码**：脱敏是解析阶段的事（`stripPassword` 在
  /// `VvParser.parse` 里做）。本端口返回原文，调用方拿到的字符串里
  /// 可能含 `password=` 行，禁止记日志（R04）。
  Future<String> readAsString(Uri uri);

  /// 把 `content://` 解析成真实文件路径。
  ///
  /// 返回 null 表示不是 content URI、或解析不出来。
  /// 单独暴露是因为 `SessionLauncher.launchSessionWithFile` 需要真实路径
  /// （原生侧直接 `new File(path)`），而 [readAsString] 的返回值里没有路径。
  Future<String?> resolveContentUri(Uri uri);

  /// 弹出系统文件选择器，返回用户选中的 `.vv` 位置；**用户取消时返回 null**。
  ///
  /// 与 [readAsString] 分成两个方法，是因为它们的失败**语义不同**：
  /// 取消选择是正常路径（静默返回，不弹错），而读失败要出提示。合成一个
  /// 「返回文本或 null」的接口后，调用方就分不清这两种 null 了。
  ///
  /// 返回的 uri 形态由平台决定：Android 是 `content://…`（选择器只给
  /// 授权引用，不给路径），桌面/iOS 常见 `file://…`。两者都由 [readAsString]
  /// 统一处理，调用方不必判形态。
  Future<Uri?> pickVvFile();
}