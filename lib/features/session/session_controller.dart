/// 会话控制器（W4.7）：**唯一**持有「正在启动」跨帧状态的地方。
///
/// 它存在的理由是 `autostart` 的**第二层守卫**（03-frontend-plan §4）：
/// 详情页的 `_autostartFired` 只在**同一个 State 实例**里有效，页面若因
/// provider 变化被重建（`DetailPage` → `DetailPage` 另一个 State），
/// 那个局部布尔会归零，于是「打开即连」变成连两次。
/// `sessionControllerProvider` 的生命周期不随 widget 走，`launching == true`
/// 时再进来的请求直接被挡——这就是第二层。
///
/// **不缓存任何凭据、不持有 ticket**：本 PR 没有 `TicketCoordinator`（PR4），
/// 控制器只描述「按钮该长什么样」。
library;

import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../domain/models/connection.dart';
import '../../domain/ports/session_launcher.dart';
import '../../providers.dart';
import 'session_handoff.dart';

/// 详情页主按钮区要表达的会话态。**不是** `TicketState`：
/// 票据是 PR4 的编排产物，这里只描述「用户点下去之后发生了什么」。
class SessionUiState {
  const SessionUiState({
    this.launching = false,
    this.error,
    this.errorCode,
    this.failedConnectionId,
  });

  /// 正在启动：主按钮 loading + 禁用，`autostart` 的第二层守卫读它。
  final bool launching;

  /// 失败文案（展示在 `k_error_banner`）。null = 无错误。
  final String? error;

  /// 失败机器码，供「诊断复制」与页面分流（R11 的 `PLATFORM_ERROR`）。
  final String? errorCode;

  /// 出错的是哪条连接。详情页比对 `id` 后决定是否渲染错误条——
  /// 否则从 A 连接失败、返回、进 B，B 上会看到 A 的错误。
  final String? failedConnectionId;

  bool get hasError => error != null;

  /// 内嵌 aSPICE 起不来，该走降级（Q2-A）。
  ///
  /// 判据是**两个码**而不是一句文案：原生在「二进制不在」时返回
  /// `ASPICE_NOT_INSTALLED`（可预期，走商店/外部客户端），通道层把它包成
  /// `PLATFORM_ERROR` 抛回来。两者都意味着「内嵌这条路走不通」，而
  /// 「超时」「被用户取消」之类的失败与内嵌能力无关，不该弹降级块。
  ///
  /// 用 `errorCode` 而不是 `error`：文案会随映射表调整，机器码不会。
  bool get needsAspiceFallback =>
      errorCode == kAspiceNotInstalled || errorCode == 'PLATFORM_ERROR';

  /// 原生在「内嵌 aSPICE 二进制不可用」时返回的码（与
  /// `SpiceLaunchResult.needsInstall` 同一个字面量）。
  static const kAspiceNotInstalled = 'ASPICE_NOT_INSTALLED';

  SessionUiState copyWith({
    bool? launching,
    String? error,
    String? errorCode,
    String? failedConnectionId,
    bool clearError = false,
  }) {
    return SessionUiState(
      launching: launching ?? this.launching,
      error: clearError ? null : (error ?? this.error),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      failedConnectionId: clearError
          ? null
          : (failedConnectionId ?? this.failedConnectionId),
    );
  }
}

/// 会话状态与启动入口。
///
/// [start] 是本 PR 里**唯一**会触发 `launchSession` 的公开方法：
/// 首页的圆钮只做导航（`autostart=true`），真正的启动在详情页首帧经
/// 本方法发起。调用点唯一，TC-087 的「3 次 pump 只 1 次 launch」才可证。
class SessionController extends Notifier<SessionUiState> {
  @override
  SessionUiState build() => const SessionUiState();

  /// 发起一次会话启动。
  ///
  /// **`launching` 守卫**：已在启动中则直接返回 false，不重复调原生。
  /// 这一条同时兜住「用户连点主按钮」与「`autostart` 跨 State 重建」两种情况。
  ///
  /// 返回是否**成功**启动（供 `autostart` 与主按钮调用方分流），
  /// 失败时 [state] 已带上错误，调用方只需渲染错误条，不必自己拼文案。
  Future<bool> start(
    Connection connection, {
    SessionLaunchMode mode = SessionLaunchMode.embedded,
  }) async {
    if (state.launching) return false;

    state = const SessionUiState(launching: true);

    final result = await ref
        .read(sessionHandoffProvider)
        .run(connection, mode: mode);

    if (result.success) {
      state = const SessionUiState();
      return true;
    }

    state = SessionUiState(
      launching: false,
      error: _messageOf(result),
      errorCode: result.failedCode ?? result.error,
      failedConnectionId: connection.id,
    );
    return false;
  }

  /// 清掉错误条（用户切走或重试时）。`launching` 不动。
  void clearError() {
    if (!state.hasError) return;
    state = state.copyWith(clearError: true);
  }

  /// 失败文案。
  ///
  /// 错误文案不在 state 里查表（02-ux §6）而是就地给出，是因为本 PR 只做了
  /// 外壳：PR4 接上 `TicketCoordinator` 后，这里的 `errorCode` 会替换成
  /// `PveError.code`，文案随之改走 9 类映射表与 `Keys.errorKey(code)`。
  /// 现在给一句能看懂的兜底，胜过把空字符串塞进错误条。
  static String _messageOf(SessionHandoffResult result) {
    if (result.failedCode == 'PLUGIN_MISSING') {
      return '当前环境不支持启动会话。';
    }
    if (result.failedCode == 'PLATFORM_ERROR') {
      return '启动会话时出了点问题，可以重试一次。';
    }
    return '连接失败，可以重试一次。';
  }
}

/// 会话状态。**非 autoDispose**：详情页被原生会话覆盖期间 widget 可能被
/// 销毁，状态若跟着走，回来时错误条与 loading 都会丢。
final sessionControllerProvider =
    NotifierProvider<SessionController, SessionUiState>(SessionController.new);

/// 会话交接流程。
///
/// 定义在 features 层而不是 `providers.dart`：它只服务详情页这一个入口，
/// 且把 `repository` / `launcher` / `credentials` 三个端口的装配收在一处，
/// 测试 override 一个 provider 就能整体替换（不必分别替三个）。
final sessionHandoffProvider = Provider<SessionHandoff>((ref) {
  return SessionHandoff(
    repository: ref.watch(connectionRepositoryProvider),
    launcher: ref.watch(sessionLauncherProvider),
    credentials: ref.watch(credentialStoreProvider),
    clock: ref.watch(clockProvider),
  );
});