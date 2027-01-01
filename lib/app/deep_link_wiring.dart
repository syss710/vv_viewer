/// 深链的**接线层**：冷启/暖启监听、失败文案映射、resolver 的 provider。
///
/// 从 `deep_link.dart` 拆出（G8：单文件 ≤250 行）。`deep_link.dart` 末尾
/// `export` 本文件的三个符号，调用方（bootstrap / connection_actions）
/// 只需 import `deep_link.dart` 一处。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../core/log.dart';
import '../core/theme/keys.dart';
import '../providers.dart';
import 'deep_link.dart';
import 'routes.dart';

/// **冷启 + 暖启**的统一接线：首帧后解析 `getInitialLink`，随后一直听
/// `uriLinkStream`。
///
/// 为什么两条路都要：冷启时 `app_links` 只在 `getInitialLink` 里交出那条
/// intent，暖启时才走流；只接一边就会出现「冷启进来的 .vv 打不开」。
/// 两者都可能与原生 intent 重复触发同一条 uri，由 [DeepLinkResolver] 的
/// 1.5s 去重窗口兜住。
///
/// [readInitial] / [stream] 是 `app_links` 的两个出口，做成参数是为了让本
/// 函数脱离平台通道可测（widget 测试里直接给一条 `StreamController`）。
///
/// **失败不阻塞启动**：初始 link 在首帧后才解析，解析失败只是不导航；任何
/// 异常都吞在内部并记日志（深链坏掉不该让 App 起不来）。
/// 返回的 [StreamSubscription] 由调用方在退出时取消。
Future<StreamSubscription<Uri>?> watchDeepLinks(
  BuildContext context,
  DeepLinkResolver resolver, {
  required Future<Uri?> Function() readInitial,
  required Stream<Uri> stream,
  required void Function(String location) push,
  GlobalKey<ScaffoldMessengerState>? messenger,
}) async {
  Future<void> handle(Uri uri) async {
    try {
      final result = await openDeepLink(context, resolver, uri, push: push);
      if (!context.mounted) return;
      final message = deepLinkFailureMessage(result, resolver);
      if (message != null) {
        // 失败留给提示通道展示，绝不导航（J5：留在库里）。
        //
        // 走注入的根 messenger，**不** `ScaffoldMessenger.maybeOf(context)`：
        // 宿主的 context 在 go_router 的 `InheritedGoRouter` 之上、不在任何
        // `Scaffold` 之下（见 `deep_link_host.dart` 文件头），`maybeOf` 恒 null，
        // TC-108 的失败文案用户永远看不到（D-2）。null 时降级为只记日志。
        final messengerState = messenger?.currentState;
        messengerState
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              key: const ValueKey<String>(Keys.toast),
              content: Text(message),
            ),
          );
      }
    } catch (e) {
      Log.error(LogTags.router, 'deep link: unexpected failure', e);
    }
  }

  try {
    final initial = await readInitial();
    if (initial != null && context.mounted) await handle(initial);
  } catch (e) {
    Log.warn(LogTags.router, 'deep link: initial link unavailable');
    // 不 rethrow：拿不到初始链接不等于启动失败。
  }
  return stream.listen(
    handle,
    onError: (Object e) => Log.warn(LogTags.router, 'deep link: stream error'),
  );
}

/// 失败码 → 一句给用户看的话；成功或「已提示过」返回 null。
///
/// 文案取自 `Keys.errorKey` 的 `k_err_*` 体系：`vv_parse` 的 `{missing}` 由
/// [DeepLinkInvalid.missing] 替换。这里是唯一映射点，页面不重复实现。
String? deepLinkFailureMessage(
  DeepLinkResult result,
  DeepLinkResolver resolver,
) {
  if (result is! DeepLinkInvalid) return null;
  if (result.code == 'vv_parse' && resolver.consumeReadFailure()) {
    return '这个 .vv 文件读不了';
  }
  if (result.code == 'vv_parse') {
    final missing = result.missing.isEmpty ? 'host' : result.missing.join('、');
    return '.vv 缺少必需字段：$missing';
  }
  return '.vv 文件格式不支持';
}

/// provider 定义在**本文件**而非 `providers.dart`（该文件正被首页并行改动）。
final deepLinkResolverProvider = Provider<DeepLinkResolver>(
  (ref) => DeepLinkResolver(
    clock: ref.watch(clockProvider),
    credentials: ref.watch(credentialStoreProvider),
    repository: ref.watch(connectionRepositoryProvider),
    fileSource: ref.watch(vvFileSourceProvider),
  ),
);

/// 解析 → `push` 的唯一入口。**必须 `push` 不能 `go`**：`go` 会把栈替换成单页
/// 详情、返回键直接退出 App（P0-4）；`push` 后冷启栈是 `[库, 详情]`。失败**不
/// 导航**（TC-108/109）。
Future<DeepLinkResult> openDeepLink(
  BuildContext context,
  DeepLinkResolver resolver,
  Uri uri, {
  void Function(String location)? push,
}) async {
  final result = await resolver.resolve(uri);
  final location = switch (result) {
    DeepLinkVvFile(:final location) => location,
    DeepLinkSpicePlus() => Routes.pveDirect(),
    // 读取失败已在 [_readFailureReported] 记过，由调用方决定怎么提示；
    // 这里只负责「留在 `/`」。
    DeepLinkInvalid() => null,
  };
  if (location != null) {
    // 优先用注入的 push（生产 = `GoRouter.push` 本身）。没有时退回
    // `context.push`：那条路要求 context 在 `InheritedGoRouter` 之下，
    // 只对「从页面里调用」成立（`ConnectionActions.openVv` 就是这种）。
    if (push != null) {
      push(location);
    } else if (context.mounted) {
      context.push(location);
    }
  }
  return result;
}
