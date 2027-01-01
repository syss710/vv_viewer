/// 深链监听的**宿主**：挂 `MaterialApp` 之下、把「导航」显式交给生产 router。
///
/// ## D-1 的根因（两次挂错层，实测确认）
///
/// 旧挂法是 `ProviderScope → DeepLinkHost → VvApp(MaterialApp.router)`，
/// 宿主的 `context` 在 `MaterialApp` **之上**：`openDeepLink` 里
/// `context.push(location)`（go_router 扩展要 `InheritedGoRouter` 祖先）抛
/// 「No GoRouter found in context」→ 被 `watchDeepLinks` 的 `catch` 吞掉 →
/// **冷启/暖启深链永远不导航**；`ScaffoldMessenger.maybeOf` 同理恒 null（D-2）。
///
/// 但**只把宿主挪进 `MaterialApp.builder` 并不够**（实测 `router=false`）：
/// go_router 17.5 的 `InheritedGoRouter` 包在 `_CustomNavigator` 之外、由
/// `builderWithNav` 生成，而 `MaterialApp.router` 的 `builder` 在它**之上**
/// （`builder(context, Navigator)`）——所以 `builder` 的 context 里照样找不到
/// GoRouter。`ScaffoldMessenger` 倒是在（MaterialApp 自己挂的根 messenger）。
///
/// ## 因此本宿主**不再依赖 context 查找**，改收两个注入的句柄
///
/// - [push]：导航出口。生产传 `VvAppState.router.push`（同一份路由实例，
///   语义与 `context.push` 完全一致：push 而非 go，栈是 `[库, 详情]`，P0-4）；
/// - [messenger]：提示出口。取 `MaterialApp` 之上的 `ScaffoldMessengerKey`，
///   于是 SnackBar 不依赖「宿主 context 下面有没有 Scaffold」。
///
/// 好处是接线层从此**不受 widget 树形状影响**：挪树不会静默关掉深链——
/// 这两条路径都有用例覆盖（`test/app/deep_link_wiring_test.dart` 的 D-1/D-2 组）。
///
/// ## 为什么在 `initState` 里 `addPostFrameCallback` 而不是直接跑
///
/// 冷启的初始 link 要 `push` 到 `/` 之上，首帧必须**先**把库页立起来——否则会
/// 出现「栈里只有详情、返回退出 App」（P0-4 的复发）。等一帧再 push，
/// 栈必然是 `[库, 详情]`。
///
/// 监听失败一律只记日志：深链坏掉是「打不开那个文件」，不是「App 起不来」。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'deep_link.dart';

class DeepLinkHost extends ConsumerStatefulWidget {
  const DeepLinkHost({
    super.key,
    required this.readInitialLink,
    required this.linkStream,
    required this.push,
    required this.messenger,
    required this.child,
  });

  /// `AppLinks().getInitialLink` 的等价物；null 表示这次启动没有初始 link。
  final Future<Uri?> Function() readInitialLink;

  /// 暖启的 uri 流（`AppLinks().uriLinkStream`）。
  final Stream<Uri> linkStream;

  /// 导航出口（生产是 `GoRouter.push`）。
  ///
  /// 收句柄而不是在内部 `context.push`：见文件头「D-1 的根因」——接线层的
  /// context 是否找得到 GoRouter 取决于 widget 树形状，那不该是深链能否工作的
  /// 前提。传入的那份是**生产 router 实例本身**，不是另拼的路由表。
  final void Function(String location) push;

  /// 提示出口（生产是 `MaterialApp` 之上的 `GlobalKey<ScaffoldMessengerState>`）。
  ///
  /// null 表示没有可挂的 messenger（例如只 pump 一个页面的单页测试）——
  /// 此时失败提示降级为只记日志，绝不让深链链路炸掉。
  final GlobalKey<ScaffoldMessengerState>? messenger;

  /// 路由表（`MaterialApp.router` 的 `Navigator`）。宿主自身不渲染任何东西，
  /// 只把它原样透出。
  final Widget child;

  @override
  ConsumerState<DeepLinkHost> createState() => _DeepLinkHostState();
}

class _DeepLinkHostState extends ConsumerState<DeepLinkHost> {
  StreamSubscription<Uri>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  /// 首帧后才接线。`mounted` 在这里恒为 true（回调排队在首帧后），
  /// 但仍判一次：热重载/测试替换树时这一帧可能已被卸载。
  Future<void> _attach() async {
    if (!mounted) return;
    final resolver = ref.read(deepLinkResolverProvider);
    _sub = await watchDeepLinks(
      context,
      resolver,
      readInitial: widget.readInitialLink,
      stream: widget.linkStream,
      push: widget.push,
      messenger: widget.messenger,
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}