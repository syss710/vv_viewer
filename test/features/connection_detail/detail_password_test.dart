/// 会话密码相关用例：TC-090 / 091 / 092。
///
/// 三条都在守同一件事：**密码不留在不该留的地方**——
/// 不进「复制连接信息」（TC-090）、不进持久化的可见状态（TC-091）、
/// 不进剪贴板超过 30 秒（TC-092）。
///
/// 剪贴板用 `SystemChannels.platform` 的 `Clipboard.setData` 拦截来读，
/// 而不是 `Clipboard.getData`：测试环境没有真实剪贴板，`getData` 会返回
/// 上一次**真实**运行的残留，断言就变成不可复现的。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/design_system/widgets/vv_toast.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/ports/credential_store.dart';

import '../../helpers/fakes.dart';
import 'detail_harness.dart';
import 'detail_seed.dart';

/// 拦截 `Clipboard.setData` / `getData`，做一个**内存剪贴板**。
///
/// 返回值是「读取器」：每次调用拿到当前剪贴板内容。
///
/// 两个方法都要接：`PasswordRow` 清空之前会把剪贴板**读回来比对内容**
/// （确认现在放的还是它写进去的那份密码），只接 `setData` 会让这次读取
/// 拿到空结果 → 该清的没清 → TC-092 红。
String Function() interceptClipboard(WidgetTester tester) {
  var text = '';
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      switch (call.method) {
        case 'Clipboard.setData':
          final args = call.arguments as Map<dynamic, dynamic>;
          text = (args['text'] as String?) ?? '';
        case 'Clipboard.getData':
          // 必须回一个 map：回 null 表示「通道里没有内容」，比对会当成读不到。
          return <String, dynamic>{'text': text};
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return () => text;
}

/// 带会话密码的连接 + 已写入 Keystore 的密码。
FakeCredentialStore seedCredentials({String? id}) {
  final connId = id ?? detailPve().id;
  return FakeCredentialStore({
    CredentialStore.sessionPasswordKey(connId): kSeedPassword,
  });
}

void main() {
  // toast 挂根 Overlay 且带 2s 自动隐藏 Timer，测试结束若不清理会 pending。
  tearDown(() => VvToastQueue.instance.clear());

  group('TC-090 「复制连接信息」不含密码', () {
    testWidgets('复制后剪贴板文本不含密码值，且密码行显示掩码', (tester) async {
      final conn = detailPve();
      final read = interceptClipboard(tester);

      await pumpDetail(
        tester,
        seed: [conn],
        credentials: seedCredentials(id: conn.id),
      );

      // 打开 ⋮ → 复制连接信息。
      await tester.tap(find.byKey(const ValueKey<String>(Keys.detailMore)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>(Keys.menuCopy)));
      await tester.pumpAndSettle();

      final copied = read();
      expect(copied, isNotEmpty, reason: '确实写了剪贴板（否则下面的断言恒真）');
      expect(
        copied.contains(kSeedPassword),
        isFalse,
        reason: '复制连接信息绝不含密码（S-2）',
      );
      // 密码行仍是掩码。
      expect(
        find.byKey(const ValueKey<String>(Keys.passwordMasked)),
        findsOneWidget,
      );
      // 密码明文不在这棵树上。
      expect(findTextInTree(tester, kSeedPassword), isFalse);
    });
  });

  group('TC-091 密码默认掩码、点击可见、离开重进仍掩码', () {
    testWidgets('默认掩码；点击后可见；重进恢复掩码', (tester) async {
      final conn = detailPve();
      final credentials = seedCredentials(id: conn.id);

      final h = await pumpDetail(tester, seed: [conn], credentials: credentials);

      // 1) 默认掩码。
      expect(
        find.byKey(const ValueKey<String>(Keys.passwordMasked)),
        findsOneWidget,
      );
      expect(findTextInTree(tester, kSeedPassword), isFalse);

      // 2) 点眼睛 → 明文可见。
      await tester.tap(
        find.byKey(const ValueKey<String>(Keys.btnTogglePassword)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>(Keys.passwordMasked)),
        findsNothing,
      );
      expect(findTextInTree(tester, kSeedPassword), isTrue);

      // 3) 离开详情再进 → 仍为掩码（不持久化，S-6）。
      await h.go(tester, '/');
      await h.go(tester, '/connection/${conn.id}');

      expect(
        find.byKey(const ValueKey<String>(Keys.passwordMasked)),
        findsOneWidget,
        reason: '重进必须是掩码——明文可见性不得持久化',
      );
      expect(findTextInTree(tester, kSeedPassword), isFalse);
    });

    testWidgets('无会话密码时不渲染密码行', (tester) async {
      final conn = detailPve(hasSessionPassword: false);
      await pumpDetail(tester, seed: [conn]);

      expect(
        find.byKey(const ValueKey<String>(Keys.btnTogglePassword)),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.passwordMasked)),
        findsNothing,
      );
    });
  });

  group('TC-092 复制密码 30s 后清空剪贴板', () {
    testWidgets('立即有值；FakeClock.advance(30s) 后为空', (tester) async {
      final conn = detailPve();
      final clock = FakeClock(detailBase);
      final read = interceptClipboard(tester);

      await pumpDetail(
        tester,
        seed: [conn],
        credentials: seedCredentials(id: conn.id),
        clock: clock,
      );

      await tester.tap(find.byKey(ValueKey<String>(Keys.copyKey('password'))));
      await tester.pumpAndSettle();

      expect(read(), kSeedPassword, reason: '复制后剪贴板应有密码');

      // 推进注入时钟 30s（**不**真的等 30 秒：清理逻辑看的是 Clock）。
      clock.advance(const Duration(seconds: 30));
      // 清理由每秒一次的 tick 比对触发，给它一次 tick 的机会。
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(read(), '', reason: '30s 后剪贴板必须被清空');
    });

    testWidgets('离开页面时也清剪贴板', (tester) async {
      final conn = detailPve();
      final read = interceptClipboard(tester);

      final h = await pumpDetail(
        tester,
        seed: [conn],
        credentials: seedCredentials(id: conn.id),
      );

      await tester.tap(find.byKey(ValueKey<String>(Keys.copyKey('password'))));
      await tester.pumpAndSettle();
      expect(read(), kSeedPassword);

      await h.go(tester, '/');
      await tester.pumpAndSettle();

      expect(read(), '', reason: 'dispose 时必须清剪贴板（TC-092 后半句）');
    });

    testWidgets('复制密码后又复制了别的东西：30s 到点也不误清用户的内容', (tester) async {
      final conn = detailPve();
      final clock = FakeClock(detailBase);
      final read = interceptClipboard(tester);

      await pumpDetail(
        tester,
        seed: [conn],
        credentials: seedCredentials(id: conn.id),
        clock: clock,
      );

      await tester.tap(find.byKey(ValueKey<String>(Keys.copyKey('password'))));
      await tester.pumpAndSettle();
      expect(read(), kSeedPassword, reason: '先确实复制了密码');

      // 用户随后复制了自己的东西：剪贴板里已经不是那份密码了。
      await Clipboard.setData(const ClipboardData(text: '用户自己的内容'));
      expect(read(), '用户自己的内容');

      clock.advance(const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        read(),
        '用户自己的内容',
        reason: '清之前要比对内容：已经不是我们的那份，就不能抹掉',
      );
    });

    testWidgets('未复制过密码时不会误清别人的剪贴板', (tester) async {
      final conn = detailPve();
      final read = interceptClipboard(tester);
      final h = await pumpDetail(
        tester,
        seed: [conn],
        credentials: seedCredentials(id: conn.id),
      );

      // 先替用户「复制了别的东西」：直接往拦截器里写一个值。
      await Clipboard.setData(const ClipboardData(text: '用户自己的内容'));
      await h.go(tester, '/');
      await tester.pumpAndSettle();

      expect(
        read(),
        '用户自己的内容',
        reason: '我们没放过密码，就不该抹掉用户自己复制的内容',
      );
    });
  });
}

/// 树上是否有某个精确文案的 `Text`。
///
/// **不是 `find.text`**：G4 禁的是那个 finder API（它按文案定位控件）。
/// 这里是在**已知敏感值**的情况下搜索树上有没有它，用途相反——是用来
/// 证明「它不在」。用 `byWidgetPredicate` 实现，语义清晰且不引入
/// 「按文案查找控件」的习惯。
bool findTextInTree(WidgetTester tester, String needle) {
  final finder = find.byWidgetPredicate(
    (w) => w is Text && (w.data?.contains(needle) ?? false),
  );
  return finder.evaluate().isNotEmpty;
}
