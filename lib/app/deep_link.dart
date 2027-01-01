/// 深链收权（03-frontend-plan §4 / 02-ux D1·D2·J5）。**唯一入口**：`app_links`
/// 的 `getInitialLink` / `uriLinkStream`、文件选择器的 `.vv`、`content://` /
/// `file://` / `spice+https` 都收敛为 [DeepLinkResolver.resolve] → sealed
/// [DeepLinkResult]。纯逻辑类，故 TC-103~109 可直接断言返回值；`push` 由
/// [openDeepLink] 执行。
///
/// 结果类型在 `deep_link_result.dart`（G8 拆文件）。本文件只留三段：
/// **收敛 uri → 解析 → push**。
library;

import 'dart:async';


import '../core/log.dart';
import '../domain/models/connection.dart';
import '../domain/models/connection_type.dart';
import '../domain/models/session_options.dart';
import '../domain/ports/connection_repository.dart';
import '../domain/ports/credential_store.dart';
import '../domain/ports/vv_file_source.dart';
import '../domain/services/clock.dart';
import '../domain/services/natural_key.dart';
import '../domain/services/strip_password.dart';
import '../domain/services/ticket_policy.dart';
import '../domain/services/ulid.dart';
import '../domain/services/vv_parser.dart';

export 'deep_link_host.dart' show DeepLinkHost;

export 'deep_link_wiring.dart'
    show
        watchDeepLinks,
        deepLinkFailureMessage,
        deepLinkResolverProvider,
        openDeepLink;
import 'deep_link_result.dart';

export 'deep_link_result.dart'
    show DeepLinkResult, DeepLinkVvFile, DeepLinkSpicePlus, DeepLinkInvalid;

/// 依赖全注入（Clock / CredentialStore / Repository / FileSource），可脱离
/// widget 单测，时间与去重边界都能精确断言。
class DeepLinkResolver {
  DeepLinkResolver({
    required Clock clock,
    required CredentialStore credentials,
    required ConnectionRepository repository,
    required VvFileSource fileSource,
    Duration dedupeWindow = defaultDedupeWindow,
  }) : _clock = clock,
       _credentials = credentials,
       _repo = repository,
       _files = fileSource,
       _dedupeWindow = dedupeWindow;

  /// 同 uri 去重窗口。Android 打开 `.vv` 会**同时**触发原生 intent 与 `app_links`
  /// 流回调（实测 150–900ms）；1.5s 覆盖双回调，又不吞「返回后立刻再打开」（≥2s）。
  static const Duration defaultDedupeWindow = Duration(milliseconds: 1500);

  final Clock _clock;
  final CredentialStore _credentials;
  final ConnectionRepository _repo;
  final VvFileSource _files;
  final Duration _dedupeWindow;

  /// 上次**成功**解析的 (uri, 时刻, 结果)。失败不记账，便于立刻重试。
  ({Uri uri, DateTime at, DeepLinkResult result})? _last;

  /// 是否已因读取失败给过提示。双回调的第二条不该再弹一次同样的错。
  bool _readFailureReported = false;

  /// 收敛外部 uri。**不抛异常**：失败一律折叠成 [DeepLinkInvalid]。
  Future<DeepLinkResult> resolve(Uri uri) async {
    final cached = _deduped(uri);
    if (cached != null) return cached;
    final result = await _resolveUncached(uri);
    if (result is! DeepLinkInvalid) {
      _last = (uri: uri, at: _clock.now(), result: result);
    }
    return result;
  }

  /// 读走「该弹一次读取失败提示」的信号（J5 / TC-109）。
  ///
  /// 读取失败**不写历史、不记账**，于是原生与 `app_links` 的两条回调都会
  /// 各解析一次（去重窗口只对成功结果生效）。提示必须只出一次，否则用户
  /// 会看到两条一样的 toast。
  bool consumeReadFailure() {
    if (!_readFailureReported) return false;
    _readFailureReported = false;
    return true;
  }

  /// 命中窗口内同一 uri → 返回上次结果。`1500ms` 整仍算重复（闭区间）。
  DeepLinkResult? _deduped(Uri uri) {
    final last = _last;
    if (last == null || last.uri != uri) return null;
    return _clock.now().difference(last.at) > _dedupeWindow
        ? null
        : last.result;
  }

  Future<DeepLinkResult> _resolveUncached(Uri uri) async {
    // 非标准 scheme，但 `Uri` 仍按 authority 解出 host。必须先于 .vv 判断。
    if (uri.scheme.startsWith('spice+')) return _spicePlus(uri);
    const schemes = {'content', 'file'};
    if (schemes.contains(uri.scheme) ||
        uri.path.toLowerCase().endsWith('.vv')) {
      return _vvFile(uri);
    }
    Log.warn(LogTags.router, 'deep link: unsupported uri');
    return const DeepLinkInvalid('unsupported');
  }

  Future<DeepLinkResult> _vvFile(Uri uri) async {
    final String content;
    try {
      content = await _files.readAsString(uri);
    } on VvSourceUnavailableException catch (e) {
      // TC-109：读不到 → 不写历史。只记错误码，不记 uri（R04）。
      Log.warn(LogTags.router, 'deep link: vv read failed (${e.code})');
      _readFailureReported = true;
      return const DeepLinkInvalid('vv_parse');
    }
    final VvFields fields;
    try {
      fields = parseVvFields(content);
    } on ArgumentError {
      // 空文件抛 `ArgumentError`，与读失败同一出口。
      Log.warn(LogTags.router, 'deep link: vv content empty');
      return const DeepLinkInvalid('vv_parse');
    }
    if (!fields.hasEndpoint) {
      // TC-108：缺 host/端口 → `Invalid` + `{missing}`，且一次 upsert 都不调。
      final missing = [
        if (fields.host?.trim().isNotEmpty != true) 'host',
        if (fields.port == null && fields.tlsPort == null) 'port',
      ];
      Log.warn(LogTags.router, 'deep link: vv missing fields');
      return DeepLinkInvalid('vv_parse', missing: missing);
    }
    // 先归一化：带票据的 vvFile 升格为 pve → 键落节点/VM 维度（TC-105 合并）。
    final connection = normalize(_toConnection(uri, fields, content));
    final result = await _repo.upsert(connection);
    // 密码入库必须在 upsert 之后：合并时 id 是**旧**记录的，先存就会写到
    // 一个不会被读到的键上（TC-106 的真因）。
    final hasPassword = await _storeSessionPassword(result.id, fields);
    final autostart = await _shouldAutostart(result.id, hasPassword);
    Log.info(LogTags.router, 'deep link: vv ok (autostart=$autostart)');
    return DeepLinkVvFile(
      connectionId: result.id,
      autostart: autostart,
      merged: result.merged,
    );
  }

  /// 一次性票据密码 → Keystore（键 `spice|{id}`），并把缓存位回写到记录。
  ///
  /// 真实 virt-viewer 的 `.vv` **带** `password=` 行（PVE 签的一次性票据密码），
  /// 那是它唯一一次交出明文的机会：文件不保留、PVE 也不会再给。所以这里必须
  /// 存下来，否则详情页只能要求用户手填一个他根本不知道的值。
  ///
  /// 失败（Keystore 不可用）不阻断：记录已在库里，详情页会落「需登录」，
  /// 用户手填即可——比整个深链失败要轻。
  Future<bool> _storeSessionPassword(String id, VvFields fields) async {
    final pwd = fields.password;
    if (pwd == null || pwd.isEmpty) return false;
    final key = CredentialStore.sessionPasswordKey(id);
    if (!await _credentials.save(key, pwd)) {
      Log.warn(LogTags.router, 'deep link: session password save failed');
      return false;
    }
    // 缓存位是派生数据：写成功才置 true，读方据此决定是否需要重填。
    final stored = await _repo.getById(id);
    if (stored != null && !stored.hasSessionPassword) {
      await _repo.replace(id, stored.copyWith(hasSessionPassword: true));
    }
    return true;
  }

  /// 字段 → v2 记录。`id` 走注入时钟；命中同键时 upsert 保留旧 id。
  Connection _toConnection(Uri uri, VvFields fields, String content) {
    final now = _clock.now();
    return Connection(
      id: Ulid.generate(time: now),
      source: ConnectionSource.vvFile,
      type: ConnectionType.fromString(fields.type ?? 'spice'),
      title: fields.title,
      host: fields.host,
      port: fields.port,
      tlsPort: fields.tlsPort,
      proxy: fields.proxy,
      // **脱敏副本**（F1/R04）`password=` 绝不进库；只有 `file://` 能落真实路径。
      rawContent: stripPassword(content),
      lastVvPath: uri.scheme == 'file' ? uri.toFilePath() : null,
      options: SessionOptions(
        fullscreen: fields.fullscreen,
        usbRedir: fields.enableUsbredir ?? false,
        smartcard: fields.enableSmartcard ?? false,
        audio: fields.enableAudio ?? false,
      ),
      createdAt: now,
    );
  }

  /// 是否请求自动启动（D2 / TC-106 / TC-107）。
  ///
  /// 两道闸，缺一不可：
  /// 1. **余量 > [TicketPolicy.launchMinRemaining]（15s）**。取 `>` 而非 `>=`：
  ///    15s 整属「必须重取」侧（`needsRefresh` 用 `<=`），两侧互补才不会掉进
  ///    「既不重取也不 autostart」的黑洞。
  /// 2. **会话密码真能取到**。没有 `password=` 行的 `.vv` 不该 autostart——
  ///    握手必失败，用户只会看到一个 401；落详情让他看见「需登录」才是对的。
  ///
  /// [freshlyStored] 是本次刚写入 Keystore、但**尚未**读回记录时就能确定的
  /// 那一位。它让 `repo.replace` 之前的判断也不必依赖读盘往返。
  Future<bool> _shouldAutostart(String id, bool freshlyStored) async {
    final stored = await _repo.getById(id);
    final issuedAt = stored?.ticketIssuedAt;
    if (issuedAt == null) return false;
    final remaining = TicketPolicy.ttl - _clock.now().difference(issuedAt);
    if (remaining <= TicketPolicy.launchMinRemaining) return false;
    if (!(freshlyStored || (stored?.hasSessionPassword ?? false))) return false;
    // 缓存位可能是 Keystore 失效留下的脏值（S-4 会自愈），以实际读回为准。
    final pwd = await _credentials.load(CredentialStore.sessionPasswordKey(id));
    return pwd != null && pwd.isNotEmpty;
  }

  /// `spice+https` / `spice+http` → `/pve`。缺 host 视为解析失败。
  DeepLinkResult _spicePlus(Uri uri) {
    if (uri.host.isEmpty) {
      Log.warn(LogTags.router, 'deep link: spice link without host');
      return const DeepLinkInvalid('vv_parse', missing: ['host']);
    }
    // `spice+http` 是**明文**：scheme 为 `spice+http`，用 `!= 'spice'` 会把
    // 它误判成 TLS/443（实际连不上）。只有 spice / spice+http 是明文。
    final useTls = uri.scheme != 'spice' && uri.scheme != 'spice+http';
    final port = uri.hasPort ? uri.port : (useTls ? 443 : 80);
    return DeepLinkSpicePlus(
      host: uri.host.toLowerCase(),
      port: port,
      useTls: useTls,
    );
  }
}
