/// 本文件只放 W4.1 页面层需要的 Fake。
///
/// `test/helpers/fakes.dart` 里已有 `MemoryStore` / `FakeCredentialStore` /
/// `FakeClock`，**不要**在这里重定义——同名两个类会让 `import` 冲突，
/// 也会让「改了哪个 Fake」变成猜谜。
library;

import 'dart:async';

import 'package:flutter/services.dart';

import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/pve_host.dart';
import 'package:vv_viewer/domain/models/settings.dart';
import 'package:vv_viewer/domain/ports/connection_repository.dart';
import 'package:vv_viewer/domain/ports/session_launcher.dart';
import 'package:vv_viewer/domain/ports/vv_file_source.dart';
import 'package:vv_viewer/models/spice_launch_result.dart';

/// 可控的连接仓库 Fake。
///
/// 三条能力是本组用例的硬需求：
/// 1. **[emitWhenAsked]**：不主动播首值，用来构造「首帧未就绪」（TC-112）；
/// 2. **[failStream]**：让流直接报错，覆盖错误分支；
/// 3. **[watchCount]**：断言页面没有重复订阅（重复订阅会让每次写都触发多帧重建）。
class FakeConnectionRepository implements ConnectionRepository {
  FakeConnectionRepository({
    List<Connection> initial = const [],
    this.emitOnSubscribe = true,
  }) : _connections = List<Connection>.from(initial);

  /// 订阅时是否立即播一帧当前值。
  ///
  /// 置 false 时流保持「已连接但无事件」——这正是 `AsyncValue.loading` 的形态，
  /// 也是页面必须渲染骨架屏而不是空态的时刻（TC-112）。
  final bool emitOnSubscribe;

  List<Connection> _connections;

  final StreamController<List<Connection>> _connCtl =
      StreamController<List<Connection>>.broadcast(sync: true);
  final StreamController<List<PveHost>> _hostCtl =
      StreamController<List<PveHost>>.broadcast(sync: true);

  /// 流订阅次数（断言无重复订阅）。
  int watchCount = 0;

  /// 置 true 后 [watchConnections] 返回一条立即报错的流。
  bool failStream = false;

  /// 置 true 后 upsert / replace / delete 抛异常（模拟落盘失败）。
  ///
  /// TC-099 要断言「写库失败 → `k_err_save` 且弹层不关」，没有这个开关就只能
  /// 去 mock 真实仓库的写队列，那会把一条 UI 用例变成数据层用例。
  bool failWrites = false;

  /// upsert 调用计数与入参快照（TC-105 断言合并次数）。
  int upsertCount = 0;
  final List<Connection> upserted = [];

  /// touch 调用计数（断言「进详情不 touch」，P1-2）。
  int touchCount = 0;

  /// delete 调用计数与入参快照（GAP-1：删除确认 → `purgeCredential` 传递链）。
  ///
  /// 只记 [deletedKeys] 不够：那是「结果对不对」，本清单要断的是
  /// **「参数传没传」**。`k_delete_purge_cred` 默认值若被改错，界面一切正常，
  /// 只有这里能看见 `deleteCredentials` 变成了 false。
  int deleteCallCount = 0;
  final List<bool> deleteCredentialsLog = [];
  final List<String> deletedIds = [];

  @override
  Stream<List<Connection>> watchConnections() {
    watchCount++;
    if (failStream) {
      return Stream<List<Connection>>.error(StateError('stream failed'));
    }
    if (emitOnSubscribe) {
      // 用 `Stream.multi` 而非 `async*` + `yield`：同步首帧是断言
      // 「第一帧就有数据」的前提，`async*` 必然晚一个微任务。
      return Stream<List<Connection>>.multi((controller) {
        controller.add(List<Connection>.unmodifiable(_connections));
        final sub = _connCtl.stream.listen(
          controller.add,
          onError: controller.addError,
        );
        controller.onCancel = sub.cancel;
      });
    }
    return _connCtl.stream;
  }

  /// 手动推一帧新列表（触发页面重建）。
  void emit(List<Connection> next) {
    _connections = List<Connection>.from(next);
    _connCtl.add(List<Connection>.unmodifiable(_connections));
  }

  @override
  Stream<List<PveHost>> watchPveHosts() => _hostCtl.stream;

  @override
  Future<Connection?> getById(String id) async {
    for (final c in _connections) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  Future<UpsertResult> upsert(Connection connection) async {
    if (failWrites) throw StateError('write failed');
    upsertCount++;
    upserted.add(connection);
    final existing = _connections.indexWhere((c) => c.id == connection.id);
    if (existing >= 0) {
      _connections[existing] = connection;
      emit(_connections);
      return UpsertResult.merge(connection.id);
    }
    _connections = [..._connections, connection];
    emit(_connections);
    return UpsertResult.insert(connection.id);
  }

  @override
  Future<void> delete(String id, {bool deleteCredentials = true}) async {
    deleteCallCount++;
    deleteCredentialsLog.add(deleteCredentials);
    deletedIds.add(id);
    _connections = _connections.where((c) => c.id != id).toList();
    emit(_connections);
  }

  @override
  Future<void> touch(String id, {DateTime? at}) async {
    touchCount++;
  }

  /// rememberPveHost 调用计数与入参快照。
  ///
  /// 「最近 PVE 主机只在会话启动成功后写入」这条规则唯一的黑盒证据就在这里：
  /// 失败路径上它必须是 0，成功路径上必须恰好是 1 条且字段对齐记录的 `pve`。
  int rememberHostCount = 0;
  final List<PveHost> rememberedHosts = [];

  /// 置 true 后 [rememberPveHost] 抛异常（模拟落盘失败）。
  ///
  /// 用来钉住「记账失败不得把一次成功连接变成失败」——`SessionHandoff` 必须
  /// 吞掉它并照常返回 ok。
  bool failRememberHost = false;

  @override
  Future<void> rememberPveHost(PveHost host) async {
    if (failRememberHost) throw StateError('remember failed');
    rememberHostCount++;
    rememberedHosts.add(host);
  }

  @override
  Future<void> replace(String id, Connection next) async {
    if (failWrites) throw StateError('write failed');
    final i = _connections.indexWhere((c) => c.id == id);
    if (i < 0) return;
    _connections[i] = next;
    emit(_connections);
  }

  @override
  Future<Settings> readSettings() async => Settings.defaults;

  @override
  Future<void> writeSettings(SettingsPatch patch) async {}

  @override
  Future<MigrationReport> ensureMigrated() async => MigrationReport.empty;

  /// 释放控制器；测试里用 `addTearDown(repo.dispose)`。
  void dispose() {
    _connCtl.close();
    _hostCtl.close();
  }
}

/// 会话启动 Fake：记录次数与入参，可返失败。
///
/// MVP 的真机会话由原生 Activity 承载，`flutter_test` 驱动不了，
/// 所以「启动了没有、启动了几次、参数对不对」全部靠这个 Fake 断言
/// （04-test-plan §2.7 N-1：不上报「会话可用」）。
class FakeSessionLauncher implements SessionLauncher {
  FakeSessionLauncher({
    this.available = true,
    this.launchSucceeds = true,
    this.failureCode = 'LAUNCH_ERROR',
    this.throwPlatformError = false,
  });

  bool available;
  bool launchSucceeds;

  /// 失败时 `SpiceLaunchResult.error` 的字面量。
  ///
  /// 默认 `LAUNCH_ERROR`（既有用例的口径，一字未改）。Q2-A 的降级块只有原生
  /// 返回 `ASPICE_NOT_INSTALLED`（内嵌二进制不可用）时才该出现，因此新增本
  /// 字段让用例能造出那个码——见
  /// `test/features/connection_detail/aspice_fallback_test.dart`。
  String failureCode;

  /// 置 true 后 [launchSession] 抛 `PlatformException`（R11 的通道异常分支）。
  bool throwPlatformError;

  int launchCount = 0;
  int launchWithFileCount = 0;
  int endCount = 0;

  /// [openStore] 被调次数（降级块的「前往应用商店」断言用）。
  int openStoreCount = 0;

  final List<SessionLaunchRequest> requests = [];

  @override
  Future<bool> isAvailable({SessionLaunchMode? mode}) async => available;

  @override
  Future<SpiceLaunchResult> launchSession(SessionLaunchRequest request) async {
    launchCount++;
    requests.add(request);
    if (throwPlatformError) {
      throw PlatformException(code: 'CHANNEL_ERROR');
    }
    return launchSucceeds
        ? SpiceLaunchResult(success: true)
        : SpiceLaunchResult(success: false, error: failureCode);
  }

  @override
  Future<SpiceLaunchResult> launchSessionWithFile(
    String filePath, {
    SessionLaunchMode mode = SessionLaunchMode.embedded,
  }) async {
    launchWithFileCount++;
    return launchSucceeds
        ? SpiceLaunchResult(success: true)
        : SpiceLaunchResult(success: false, error: 'LAUNCH_ERROR');
  }

  @override
  Future<bool> endSession() async {
    endCount++;
    return true;
  }

  @override
  Future<bool> openStore() async {
    openStoreCount++;
    return true;
  }
}

/// `.vv` 读取 Fake：可按 URI 预设内容或失败。
///
/// TC-109 的失败分支必须是 [VvSourceUnavailableException] 而不是
/// `FileSystemException`——domain 层看不见平台异常，页面只认这一种。
class FakeVvFileSource implements VvFileSource {
  FakeVvFileSource({Map<String, String>? contents, Set<String>? failing})
    : _contents = {...?contents},
      _failing = {...?failing};

  final Map<String, String> _contents;
  final Set<String> _failing;

  /// `content://` → 真实路径的映射（默认把最后一段当文件名）。
  final Map<String, String> resolvedPaths = {};

  int readCount = 0;

  @override
  Future<String> readAsString(Uri uri) async {
    readCount++;
    final key = uri.toString();
    if (_failing.contains(key)) {
      throw const VvSourceUnavailableException('read_failed');
    }
    final text = _contents[key];
    if (text == null) {
      throw const VvSourceUnavailableException('not_found');
    }
    return text;
  }

  @override
  Future<String?> resolveContentUri(Uri uri) async => resolvedPaths[uri.toString()];

  /// 文件选择器的预置结果：null = 用户取消（正常路径）。
  ///
  /// 内容仍由构造函数的 `contents` 提供（按 uri 字符串查），所以「选一个
  /// `.vv`」在测试里就是「把 nextPick 指到已备好的那条 uri」。
  Uri? nextPick;

  /// 置 true 后 [pickVvFile] 抛「选择器不可用」（模拟权限被拒）。
  bool pickFails = false;

  int pickCount = 0;

  @override
  Future<Uri?> pickVvFile() async {
    pickCount++;
    if (pickFails) {
      throw const VvSourceUnavailableException('unresolvable_uri');
    }
    return nextPick;
  }
}