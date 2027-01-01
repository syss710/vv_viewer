/// GAP-1（**P0**）：删除确认 → `purgeCredential` 传递链。
///
/// 为什么这条链是 P0：`DetailActions.delete()` 把弹层返回的
/// `purgeCredential` 直接当 `deleteCredentials` 传给仓库
/// （`detail_actions.dart` 的 `delete(...)`）。这条线断了有两种形态，
/// 两种都是用户看不见的数据事故：
///
/// - **勾了没删**：用户以为密码被清掉了，实际还躺在 Keystore 里；
/// - **没勾却删了**：用户以为密码还在，下次连接才发现要重填。
///
/// 仓库层早有测试（`prefs_connection_repository_test.dart` 的
/// `deletedKeys.length == 2` / `isEmpty` 两条），**缺的正是 UI 这一段**：
/// 弹层默认值、勾选交互、返回值 → `deleteCredentials` 参数。
///
/// 断言分两层，缺一不可：
/// 1. **参数层** —— `FakeConnectionRepository.deleteCredentialsLog`，
///    证明布尔真的被传下去了；
/// 2. **结果层** —— `FakeCredentialStore.deletedKeys`，证明键真的被删。
///    只断第 1 层会被「传了没删」骗过；只断第 2 层会被「碰巧删对了」骗过。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';


import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';
import 'detail_harness.dart';
import 'detail_seed.dart';

/// 打开详情页 ⋮ → 删除，停在确认弹层上。
///
/// 弹层用 `showModalBottomSheet`（`isScrollControlled: true`），入场是
/// 250ms 的位移动画，所以这里 `pumpAndSettle` 而不是固定帧数：
/// 弹层里没有循环动画，settle 是安全的。
Future<void> openDeleteSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>(Keys.detailMore)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>(Keys.menuDelete)));
  await tester.pumpAndSettle();
}

/// 弹层里那个复选项现在是不是「已勾」。
///
/// 读 `Checkbox.value` 而不是读文案：文案会改，勾选状态是行为契约。
bool purgeChecked(WidgetTester tester) {
  final box = tester.widget<Checkbox>(
    find.descendant(
      of: find.byKey(const ValueKey<String>(Keys.deletePurgeCred)),
      matching: find.byType(Checkbox),
    ),
  );
  return box.value ?? false;
}

void main() {
  group('GAP-1 删除确认弹层结构', () {
    testWidgets('点 ⋮ → 删除 → 弹层打开，四个 key 都在', (tester) async {
      await pumpDetail(tester, seed: [detailPve()]);
      await openDeleteSheet(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.deleteSheet)),
        findsOneWidget,
        reason: '删除必须走确认弹层，不能一点就删',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.deleteConfirm)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.deleteCancel)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.deletePurgeCred)),
        findsOneWidget,
      );
    });

    testWidgets('清密码复选项默认勾选（03-ui-design §5.1 / TC-101）', (tester) async {
      await pumpDetail(tester, seed: [detailPve()]);
      await openDeleteSheet(tester);

      expect(
        purgeChecked(tester),
        isTrue,
        reason: '默认值必须为 true：改成 false 会让「删除连接」不再清密码，'
            '而界面上完全看不出来',
      );
    });
  });

  group('GAP-1 purgeCredential → deleteCredentials 传递链', () {
    testWidgets('默认（勾选）确认 → deleteCredentials == true（整键原样传给仓库）', (
      tester,
    ) async {
      final conn = detailPve(id: 'conn-purge');
      final h = await pumpDetail(tester, seed: [conn]);

      await openDeleteSheet(tester);
      expect(purgeChecked(tester), isTrue);
      await tester.tap(find.byKey(const ValueKey<String>(Keys.deleteConfirm)));
      await settlePage(tester);

      expect(h.repository.deleteCallCount, 1, reason: '确认后必须恰好删一次');
      expect(
        h.repository.deletedIds,
        <String>['conn-purge'],
        reason: '删的必须是这条连接自己的 id',
      );
      expect(
        h.repository.deleteCredentialsLog.single,
        isTrue,
        reason: 'purgeCredential 默认 true 必须原样传到仓库',
      );
      // 两个键的级联删除在**真实仓库**里做（`PrefsConnectionRepository.delete`
      // 删 `pve|…` 与 `spice|<id>` 两个键），那条链由
      // `prefs_connection_repository_test.dart` 的 TC-032/033 守着。
      // 本文件测的是 UI → 端口这一段：这里的 Fake **故意不删凭据**，
      // 正是为了让「布尔丢了」不可能被「结果碰巧对了」掩盖。
    });

    testWidgets('取消勾选后确认 → deleteCredentials == false，一个键都不删', (
      tester,
    ) async {
      final conn = detailPve(id: 'conn-keep');
      final cred = FakeCredentialStore();
      final h = await pumpDetail(tester, seed: [conn], credentials: cred);

      await openDeleteSheet(tester);
      await tester.tap(
        find.byKey(const ValueKey<String>(Keys.deletePurgeCred)),
      );
      await tester.pump();
      expect(
        purgeChecked(tester),
        isFalse,
        reason: '点一下复选项必须真的取消勾选（整行可点，见 PurgeCredentialCheckbox）',
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.deleteConfirm)));
      await settlePage(tester);

      expect(h.repository.deleteCallCount, 1);
      expect(
        h.repository.deleteCredentialsLog.single,
        isFalse,
        reason: '取消勾选必须传 false，否则用户「保住密码」的意图被静默推翻',
      );
      expect(
        cred.deletedKeys,
        isEmpty,
        reason: 'deleteCredentials=false 时不得调用 CredentialStore.delete',
      );
    });

    testWidgets('点取消 → 仓库 delete 一次都不调，凭据不动，仍在本页', (tester) async {
      final conn = detailPve(id: 'conn-cancel');
      final cred = FakeCredentialStore();
      final h = await pumpDetail(tester, seed: [conn], credentials: cred);

      await openDeleteSheet(tester);
      await tester.tap(find.byKey(const ValueKey<String>(Keys.deleteCancel)));
      await settlePage(tester);

      expect(
        h.repository.deleteCallCount,
        0,
        reason: '取消不得触发删除（`result == null` 分支）',
      );
      expect(cred.deletedKeys, isEmpty);
      expect(
        h.repository.watchConnections(),
        emitsThrough(predicate<List<Object?>>((l) => l.length == 1)),
        reason: '记录仍在库里',
      );
      expect(
        pathOf(h),
        '/connection/conn-cancel',
        reason: '取消后留在详情页，不导航',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsOneWidget,
      );
    });

    testWidgets('点弹层外遮罩关闭 → 同「取消」：不删、不导航', (tester) async {
      final conn = detailPve(id: 'conn-scrim');
      final cred = FakeCredentialStore();
      final h = await pumpDetail(tester, seed: [conn], credentials: cred);

      await openDeleteSheet(tester);
      // 点屏幕最顶端：弹层最高占 78% 高，顶部一定落在遮罩上。
      await tester.tapAt(const Offset(195, 6));
      await settlePage(tester);

      expect(
        find.byKey(const ValueKey<String>(Keys.deleteSheet)),
        findsNothing,
        reason: '点遮罩应关闭弹层',
      );
      expect(h.repository.deleteCallCount, 0, reason: '遮罩关闭返回 null');
      expect(cred.deletedKeys, isEmpty);
      expect(pathOf(h), '/connection/conn-scrim');
    });

    testWidgets('删除成功后回连接库，并出「已删除」toast', (tester) async {
      final conn = detailPve(id: 'conn-ok');
      final h = await pumpDetail(tester, seed: [conn]);

      await openDeleteSheet(tester);
      await tester.tap(find.byKey(const ValueKey<String>(Keys.deleteConfirm)));
      await settlePage(tester);

      expect(h.repository.deleteCallCount, 1);
      expect(
        find.byKey(const ValueKey<String>(Keys.pageDetail)),
        findsNothing,
        reason: '记录已不存在，详情页若留下来只会闪一帧「这条连接已不存在」',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.pageLibrary)),
        findsOneWidget,
        reason: '删除后回连接库（context.go(Routes.library)）',
      );
      expect(pathOf(h), '/');
    });
  });
}