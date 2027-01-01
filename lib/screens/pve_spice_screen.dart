import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../core/theme/keys.dart';
import '../domain/models/connection.dart';
import '../domain/models/connection_type.dart';
import '../domain/models/session_options.dart';
import '../domain/services/natural_key.dart';
import '../domain/services/strip_password.dart';
import '../domain/services/ulid.dart';
import '../models/vv_connection.dart';
import '../parsers/vv_parser.dart';
import '../providers.dart';
import '../services/app_logger.dart';
import '../services/pve_credential_service.dart';
import '../services/pve_spice_service.dart';

/// v1 `VVConnection` → v2 [Connection]。
///
/// 本页保留到 PR4（Q3-A），但 v1 写入口 `StorageService` 已随 W4.6 删除，
/// 因此取票后记历史的动作改走 v2 仓库。映射口径与 `DeepLinkResolver`
/// 的 `_toConnection` 一致：`rawContent` 存**脱敏副本**（`password=` 绝不入库），
/// 然后 `normalize` 把带票据的 vvFile 升格为 `pve`——于是同一 VM 的重复取票
/// 落在「节点 + VMID」维度合并，与旧 `saveConnection` 的 identityKey 去重等价。
///
/// `id` 用 `Ulid.generate(time: clock.now())`：本页只负责「刚取到票、还没进库」，
/// 此时没有旧 id；命中同键时 `upsert` 保留旧 id（TC-026）。
Connection connectionFromVv(VVConnection vv, {required DateTime now}) {
  final content = vv.rawContent;
  return normalize(
    Connection(
      id: Ulid.generate(time: now),
      source: ConnectionSource.vvFile,
      type: ConnectionType.fromString(vv.type.name),
      title: vv.title,
      host: vv.host,
      port: vv.port,
      tlsPort: vv.tlsPort,
      proxy: vv.proxy,
      rawContent: content == null ? null : stripPassword(content),
      // v1 的三个重定向开关是 `bool?`（未设置态）；v2 `SessionOptions` 只有
      // 非空 bool，`null` 落 false，与 `SessionOptions.fromJson` 口径一致。
      options: SessionOptions(
        fullscreen: vv.fullscreen,
        usbRedir: vv.enableUsbredir ?? false,
        smartcard: vv.enableSmartcard ?? false,
        audio: vv.enableAudio ?? false,
      ),
      createdAt: now,
    ),
    now: now,
  );
}

/// 从 PVE 直接取票据并连接 SPICE 的页面
///
/// 背景：`.vv` 里的 spiceproxy 票据只有 40 秒寿命，
/// "导出文件 → 传到手机 → 打开"必然过期，代理会返回 401 invalid ticket。
/// 这里改成由应用自己登录 PVE、现取现用，彻底绕开时间窗口。
class PveSpiceScreen extends ConsumerStatefulWidget {
  /// 从 .vv 文件进来时用于预填 VM ID / 节点 / 代理地址
  final VVConnection? connection;

  const PveSpiceScreen({super.key, this.connection});

  @override
  ConsumerState<PveSpiceScreen> createState() => _PveSpiceScreenState();
}

class _PveSpiceScreenState extends ConsumerState<PveSpiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _hostController = TextEditingController();
  final _portController = TextEditingController(text: '8006');
  final _userController = TextEditingController(text: 'root@pam');
  final _passwordController = TextEditingController();
  final _nodeController = TextEditingController(text: 'pve');
  final _vmidController = TextEditingController();
  final _proxyController = TextEditingController();

  bool _useTls = true;
  bool _showPassword = false;
  bool _isLoading = false;
  String? _errorMessage;

  /// 从 .vv 解析出的票据（用于展示原票据状态）
  SpiceProxyTicket? get _ticket =>
      widget.connection == null ? null : PveSpiceService.ticketOf(widget.connection!);

  @override
  void initState() {
    super.initState();
    _prefillFromConnection();
    _loadSavedPassword();
  }

  /// Identity of this PVE target, used to store/restore its API password.
  String get _credentialKey => PveCredentialService.keyFor(
        host: _hostController.text,
        username: _userController.text,
        node: _nodeController.text,
        vmid: int.tryParse(_vmidController.text.trim()) ?? 0,
      );

  Future<void> _loadSavedPassword() async {
    if (_passwordController.text.isNotEmpty) return;
    final saved = await PveCredentialService.load(_credentialKey);
    if (!mounted || saved == null) return;
    setState(() => _passwordController.text = saved);
  }

  void _prefillFromConnection() {
    final connection = widget.connection;
    if (connection == null) return;

    final ticket = PveSpiceService.ticketOf(connection);
    if (ticket != null) {
      _nodeController.text = ticket.node;
      _vmidController.text = ticket.vmid.toString();
    }

    final proxy = PveSpiceService.parseProxy(connection.proxy);
    if (proxy != null) {
      _proxyController.text = proxy.host;
      // spiceproxy 通常就跑在节点上，先按它预填 API 地址，仍可手动修改
      if (_hostController.text.isEmpty) {
        _hostController.text = proxy.host;
      }
    }
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _userController.dispose();
    _passwordController.dispose();
    _nodeController.dispose();
    _vmidController.dispose();
    _proxyController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim()) ?? 8006;
    final vmid = int.tryParse(_vmidController.text.trim()) ?? 0;
    final node = _nodeController.text.trim();
    final proxyHost =
        _proxyController.text.trim().isEmpty ? null : _proxyController.text.trim();

    try {
      final vvContent = await PveSpiceService.fetchFreshVv(
        host: host,
        port: port,
        useTls: _useTls,
        username: _userController.text.trim(),
        password: _passwordController.text,
        vmid: vmid,
        node: node,
        proxyHost: proxyHost,
      );

      final freshTicket = PveSpiceService.ticketOf(VVParser.parse(vvContent));
      AppLogger.info(LogTags.pve, 'fresh ticket: $freshTicket');

      final filePath = await PveSpiceService.saveToCache(vvContent, vmid);
      final connection = VVParser.parse(vvContent);

      // 记进连接历史（同一 VM 按「节点 + VMID」归并，不会重复）。
      //
      // PR3 起写入口改成 v2 仓库：v1 `storageServiceProvider` 已随 W4.6 删除，
      // 本页保留到 PR4（Q3-A），但不必再依赖 v1 存储层。`upsert` 按
      // `naturalKey` 归并，语义与旧 `saveConnection` 的 identityKey 去重一致。
      try {
        await ref.read(connectionRepositoryProvider).upsert(
          connectionFromVv(connection, now: ref.read(clockProvider).now()),
        );
      } catch (e) {
        AppLogger.warn(LogTags.pve, 'failed to save history: $e');
      }

      // Remember the API password (encrypted with an Android Keystore key) so the next
      // connection from history needs only a single tap.
      await PveCredentialService.save(_credentialKey, _passwordController.text);

      if (!mounted) return;
      // 启动交给 domain 端口（`sessionLauncherProvider`）：旧 `EmbeddedSpiceScreen`
      // 是个「进页面就 initState 启动、成功即 pop」的壳，PR3 把它收敛成无 UI 的
      // `SessionHandoff`。这里只需「按 `.vv` 文件启动」，等价于旧页的
      // `launchEmbeddedSpiceWithFile(filePath)` 路径，且不再多压一层一次性路由。
      final result = await ref
          .read(sessionLauncherProvider)
          .launchSessionWithFile(filePath);
      if (result.success) {
        if (mounted) Navigator.pop(context);
      } else if (mounted) {
        setState(() => _errorMessage = result.message ?? '启动失败');
      }
    } on PveSpiceException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (e) {
      AppLogger.error(LogTags.pve, 'connect failed', e);
      if (mounted) {
        setState(() => _errorMessage = '连接失败：$e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('从 PVE 获取 SPICE 连接', key: Key(Keys.pvePageTitle))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildExplanationCard(),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key(Keys.formFieldHost),
                controller: _hostController,
                decoration: const InputDecoration(
                  labelText: 'PVE 地址',
                  hintText: '192.168.1.10 或 pve.example.com',
                  prefixIcon: Icon(Icons.dns),
                ),
                keyboardType: TextInputType.url,
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? '请填写 PVE 地址' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _portController,
                      decoration: const InputDecoration(
                        labelText: 'API 端口',
                        prefixIcon: Icon(Icons.settings_ethernet),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        final port = int.tryParse(value?.trim() ?? '');
                        if (port == null || port <= 0 || port > 65535) {
                          return '端口无效';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('HTTPS'),
                      value: _useTls,
                      onChanged: (value) => setState(() => _useTls = value),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _userController,
                decoration: const InputDecoration(
                  labelText: '账号',
                  hintText: 'root@pam',
                  prefixIcon: Icon(Icons.person),
                ),
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? '请填写账号' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key(Keys.formFieldPassword),
                controller: _passwordController,
                obscureText: !_showPassword,
                decoration: InputDecoration(
                  labelText: '密码',
                  prefixIcon: const Icon(Icons.lock),
                  suffixIcon: IconButton(
                    icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _showPassword = !_showPassword),
                  ),
                ),
                validator: (value) =>
                    (value == null || value.isEmpty) ? '请填写密码' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key(Keys.formFieldNode),
                      controller: _nodeController,
                      decoration: const InputDecoration(
                        labelText: '节点',
                        hintText: 'pve',
                        prefixIcon: Icon(Icons.storage),
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty) ? '请填写节点名' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key(Keys.formFieldVmid),
                      controller: _vmidController,
                      decoration: const InputDecoration(
                        labelText: 'VM ID',
                        hintText: '107',
                        prefixIcon: Icon(Icons.memory),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        final vmid = int.tryParse(value?.trim() ?? '');
                        if (vmid == null || vmid <= 0) return 'VM ID 无效';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key(Keys.formFieldProxy),
                controller: _proxyController,
                decoration: const InputDecoration(
                  labelText: 'SPICE 代理地址（可留空）',
                  hintText: '留空则使用上面的 PVE 地址',
                  prefixIcon: Icon(Icons.router),
                  helperText: '默认用 PVE 地址（端口固定 3128）；填域名可能被解析到不可达地址',
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 16),
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              ElevatedButton.icon(
                key: const Key(Keys.btnFetchConnect),
                onPressed: _isLoading ? null : _connect,
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow),
                label: Text(_isLoading ? '正在获取票据...' : '获取票据并连接'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExplanationCard() {
    final ticket = _ticket;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      key: const Key(Keys.pveExplainCard),
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, color: scheme.onSecondaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '为什么要从 PVE 现取票据',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'PVE 的 SPICE 票据只在下发后 40 秒内有效。'
              '把 .vv 文件下载后再打开几乎一定过期，代理会返回 401 invalid ticket。'
              '这里由应用直接向 PVE 申请新票据并立即连接。',
              style: TextStyle(fontSize: 13, color: scheme.onSecondaryContainer),
            ),
            if (ticket != null) ...[
              const SizedBox(height: 8),
              Text(
                key: const Key(Keys.pveTicketNotice),
                ticket.isExpired
                    ? '当前 .vv 的票据已过期（签发于 ${ticket.issuedAt}，'
                        'VM ${ticket.vmid} / 节点 ${ticket.node}）'
                    : '当前 .vv 的票据仍有效（剩余 ${ticket.remaining.inSeconds} 秒）',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ticket.isExpired ? scheme.error : scheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
