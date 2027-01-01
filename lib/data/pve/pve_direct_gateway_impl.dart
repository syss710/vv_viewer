/// [PveDirectGateway] 的生产实现：登录 → 取 `.vv` → 落库，返回连接 id。
///
/// 为什么在 `lib/data/`（而不是 features）：G7 / L1 禁止
/// `lib/features/**` import `lib/data/`，所以「取票 + 落库」必须在 data 层
/// 收成一个端口，页面只依赖 `PveDirectGateway` 接口。装配点在 `main.dart`。
///
/// **不抛异常**（端口约定）：任何失败都折叠成 `PveDirectResult.failed(code)`，
/// 因为调用点是一个按钮回调——抛出会让页面崩在一个用户看不见的栈里，而用户
/// 需要的是一句「端口或密码不对」。
library;

import '../../domain/errors/pve_error.dart';
import '../../domain/models/connection.dart';
import '../../domain/models/connection_type.dart';
import '../../domain/models/pve_target.dart';
import '../../domain/ports/connection_repository.dart';
import '../../domain/ports/credential_store.dart';
import '../../domain/ports/pve_api.dart';
import '../../domain/ports/pve_direct_gateway.dart';
import '../../domain/services/clock.dart';
import '../../domain/services/ulid.dart';
import '../../domain/services/vv_parser.dart';

class PveDirectGatewayImpl implements PveDirectGateway {
  PveDirectGatewayImpl({
    required PveApi api,
    required ConnectionRepository repository,
    required CredentialStore credentials,
    required Clock clock,
  }) : _api = api,
       _repository = repository,
       _credentials = credentials,
       _clock = clock;

  final PveApi _api;
  final ConnectionRepository _repository;
  final CredentialStore _credentials;
  final Clock _clock;

  @override
  Future<PveDirectResult> fetchAndSave(PveDirectRequest request) async {
    final target = PveTarget(
      host: request.host,
      port: request.port,
      useTls: request.useTls,
      username: request.username,
      node: request.node,
      vmid: request.vmid,
    );
    // 生成一次 id 并在整条链上复用：先 upsert 记录，再按 `result.id` 落密码
    // ——两次生成 id，或先按新 id 落密码再 upsert，都会让密码挂在一个不存在
    // 的连接上（合并时 `upsert` 返回的是**既有** id）。
    final id = Ulid.generate(time: _clock.now());

    try {
      final vv = await _api.fetchFreshVv(
        target: target,
        password: request.password,
      );
      final parsed = parseVv(vv);

      // 先写两个凭据，再 upsert：缓存位是**记录里的字段**，只能在插入/合并
      // 那一次写进去。倒过来（先 upsert 再补标志）会被 `getById` 的自愈逻辑
      // 吃掉——它看到 `hasStoredCredential == true` 会去读 `pve|...`，而那时
      // 密码还没落盘，于是把标志改回 false。两条记录共用同一组键（`pve|host`
      // 是 host 级），所以插入与合并两条路径都不必担心键被覆盖。
      final credential = await _credentials.save(
        target.credentialKey,
        request.password,
      );

      final inserted = Connection(
        id: id,
        source: ConnectionSource.pve,
        type: ConnectionType.spice,
        title: parsed.title,
        host: parsed.host,
        port: parsed.port,
        tlsPort: parsed.tlsPort,
        pve: target,
        hasStoredCredential: credential,
        // 会话密码键带 id，但合并时要落到**既有** id 上，所以这里先按本次
        // 生成的 id 写；合并路径随后会把键迁到 `result.id`（见下）。
        hasSessionPassword: await _saveSessionPassword(id, parsed.password),
        createdAt: _clock.now(),
      );
      // 合并时返回的是**既有** id —— 路由必须落在既有那条记录上，否则用户
      // 点「连接」会看到一张刚被合并掉的空壳。
      final result = await _repository.upsert(inserted);

      // 合并后 id 变了：会话密码键必须跟着迁到 `result.id`，否则它挂在一条
      // 已被合并掉的记录上（`SessionHandoff` 按记录 id 读，永远读到 null）。
      if (result.merged && result.id != id && inserted.hasSessionPassword) {
        final password = await _credentials.load(
          CredentialStore.sessionPasswordKey(id),
        );
        if (password != null) {
          // **先写新键，写成功才删旧键**。反过来的话（先 delete），一旦
          // `save` 失败（Keystore 满 / 临时不可用），密码就只剩一个没人读的
          // 孤儿键——旧 id 已从记录表里被合并掉，新 id 又没有密码，
          // 于是「重新导入一次就好」变成「得手动重填密码」。
          // 顺序保证任何单点失败都至少留一份可读的副本。
          final copied = await _credentials.save(
            CredentialStore.sessionPasswordKey(result.id),
            password,
          );
          if (copied) {
            await _credentials.delete(CredentialStore.sessionPasswordKey(id));
          }
        }
        // 这里**不需要**再 `hasSessionPassword: true`：`mergeConnections` 对两个
        // 缓存位是「或」语义（旧记录为真则结果必为真，旧记录为假则新记录已为真），
        // 所以合并结果的这个位必然已经是 true。曾有一段 `if (!stored...) replace()`
        // 的死代码，条件永假，已删。
      }

      // 两个键，两个读者，**不要混**：
      // - PVE API 密码 → `target.credentialKey`（`pve|{user}@{host}:{port}`），
      //   读完它的唯一消费者是 `TicketFetcher.fetch`，之后每次
      //   `ensureFreshTicket` 都靠它；写错键的后果是首次取票能成、续票全部
      //   `InvalidCredentials('no-credential')` → 按钮永远停在「重新登录」。
      // - `.vv` 里的一次性 SPICE 会话密码 → `spice|{id}`，消费者是
      //   `SessionHandoff._loadPassword`，不存则 autostart 拿空密码握手必败。
      return PveDirectResult.ok(result.id, merged: result.merged);
    } on PveError catch (e) {
      // 9 类错误的码直接透给页面：`ErrorText.of` 按它选文案与 `k_err_*`。
      return PveDirectResult.failed(e.code);
    } catch (_) {
      // 兜底不泄露任何输入（host / 密码都不能进日志或界面）。
      return const PveDirectResult.failed('generic');
    }
  }

  /// `.vv` 的一次性 SPICE 会话密码 → `spice|{id}`。
  ///
  /// 真实 PVE 签的 `.vv` 带 `password=` 行，那是它唯一一次交出明文的机会：
  /// 文件不保留、PVE 也不会再给。不存下来，详情页只能要求用户手填一个他
  /// 根本不知道的值。
  ///
  /// 失败（Keystore 不可用）不阻断：记录已在库里，详情页会落「需登录」，
  /// 用户手填即可。
  Future<bool> _saveSessionPassword(String id, String? password) async {
    if (password == null || password.isEmpty) return false;
    return _credentials.save(CredentialStore.sessionPasswordKey(id), password);
  }
}
