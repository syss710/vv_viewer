/// TC-122 / A5：`textScaler = 2.0` 下的 8 个关键页（W7.4 / 04-test-plan §3.7）。
///
/// **A5 的原话是「2× 字号下 8 页 `takeException()` 均 null + 主按钮可点」**，
/// 它防的是两件事：
///
/// 1. **溢出**：2× 字号下 `Row`/`Column` 挤爆会抛 `RenderFlex overflow`——那在
///    真机上就是黄黑条纹，用户看到的是坏界面，而普通用例里字号是 1.0，永远
///    不会红。`takeException()` 是唯一能抓住它的入口。
/// 2. **主按钮够不到**：只断言 `findsOneWidget` 抓不到「按钮被挤到视口外」。
///    所以这里先 `ensureVisible`（页面是滚动体），再 `hitTestable()`——两者
///    分开断，「滚不到」与「点不到」才不会混成同一个红。
///
/// 8 页的选法是**每条主按钮决策 + 两个库骨架**：库（有数据 / 空态）+ 详情 5 态
/// （就绪 / 需登录 / 即将过期 / 已过期 / 失败 / 认证失败里取 5）+ 1 张 2× 基线图。
/// 详情页的 5 态正是主按钮 5 个 key，一页一个，不重不漏。
///
/// 基线图 `w74_detail_expired_textscale2_light.png` 是这一组里唯一存图的：
/// 其余 7 页的价值在断言（溢出/命中），存图只会把 320dp 那些排版噪声钉进基线。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/domain/errors/pve_error.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/ticket_state.dart';

import '../features/connection_detail/detail_seed.dart';
import 'golden_harness.dart';

/// A5 的固定字号。
const double kA5Scale = 2.0;

/// 一页的 A5 判据：怎么压、主按钮是哪个 key、要不要先滚到按钮。
typedef _PageCase = ({
  String name,
  String primaryKey,
  bool scroll,
  Future<void> Function(WidgetTester tester) pump,
});

/// 详情页 5 态（主按钮 5 个 key 各一页）。
_PageCase _detailCase(
  String name,
  String primaryKey,
  Connection conn,
  TicketState ticket,
) => (
  name: name,
  primaryKey: primaryKey,
  scroll: true,
  pump: (WidgetTester tester) async {
    await pumpDetailGolden(
      tester,
      connection: conn,
      ticket: ticket,
      textScale: kA5Scale,
    );
  },
);

void main() {
  group('A5 2× 字号下 8 个关键页', () {
    final List<_PageCase> pages = <_PageCase>[
      (
        name: '库·有数据',
        primaryKey: Keys.dockPrimary,
        // Dock 是固定底栏、不在滚动体里：它必须**首屏**就能点。
        scroll: false,
        pump: (WidgetTester tester) => pumpLibraryGolden(
          tester,
          seed: goldenSeed(),
          textScale: kA5Scale,
        ),
      ),
      (
        name: '库·空态',
        // 空态屏没有 Dock，可点的主入口是「打开 .vv」（02-ux §6）。
        primaryKey: kEmptyPrimaryKeys.first,
        scroll: false,
        pump: (WidgetTester tester) => pumpLibraryGolden(
          tester,
          seed: const <Connection>[],
          textScale: kA5Scale,
        ),
      ),
      _detailCase(
        '详情·就绪',
        Keys.btnConnect,
        detailManual(),
        const TicketReady('01JDETAILMAN00000000000B'),
      ),
      _detailCase(
        '详情·需登录',
        Keys.btnLoginConnect,
        detailPve(hasStoredCredential: false),
        const TicketNeedsLogin('01JDETAILPVE00000000000A'),
      ),
      _detailCase(
        '详情·即将过期',
        Keys.btnConnect,
        detailPve(),
        TicketValid(
          '01JDETAILPVE00000000000A',
          issuedAt: kGoldenIssuedAt,
          ttl: const Duration(seconds: 40),
        ),
      ),
      _detailCase(
        '详情·已过期',
        Keys.btnRefetchConnect,
        detailPve(),
        TicketExpired(
          '01JDETAILPVE00000000000A',
          issuedAt: detailBase.subtract(const Duration(minutes: 3)),
        ),
      ),
      _detailCase(
        '详情·可重试失败',
        Keys.btnRetry,
        detailPve(),
        const TicketFailed('01JDETAILPVE00000000000A', NetworkUnreachable()),
      ),
      _detailCase(
        '详情·认证失败',
        Keys.btnReloginConnect,
        detailPve(),
        const TicketFailed(
          '01JDETAILPVE00000000000A',
          TicketExpiredOrInvalid(),
        ),
      ),
    ];

    for (final page in pages) {
      testWidgets('${page.name}：无溢出且主按钮可点', (tester) async {
        await page.pump(tester);

        expect(
          tester.takeException(),
          isNull,
          reason: '${page.name} 在 2× 字号下不许抛（溢出/布局断言）',
        );
        await expectPrimaryHitTestable(
          tester,
          page.primaryKey,
          scroll: page.scroll,
        );
      });
    }
  });

  group('TC-122 2× 字号基线图', () {
    testWidgets('详情·已过期 @2.0 → w74_detail_expired_textscale2_light.png', (
      tester,
    ) async {
      final conn = detailPve();
      await pumpDetailGolden(
        tester,
        connection: conn,
        textScale: kA5Scale,
        ticket: TicketExpired(
          conn.id,
          issuedAt: detailBase.subtract(const Duration(minutes: 3)),
        ),
      );

      expect(tester.takeException(), isNull);
      await expectGolden(tester, 'w74_detail_expired_textscale2_light.png');
    });
  });
}
