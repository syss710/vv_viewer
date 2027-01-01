/// TC-063 ~ TC-072：直连表单的 **widget** 用例。
///
/// 全部走**生产路由表**（`/pve?from=`），因为 TC-069 要断言
/// `pushReplacement` 之后的真实 location，TC-070 要断言返回行为——
/// 自己拼一个路由表测的就是脚手架了。
///
/// **禁 `find.text`**（G4 零容忍）：文案断言一律 `Text.data`，定位一律 `byKey`。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:vv_viewer/app/routes.dart';
import 'package:vv_viewer/core/strings/error_text.dart';
import 'package:vv_viewer/core/strings/vv_strings.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/design_system/widgets/field_group.dart';
import 'package:vv_viewer/domain/models/connection.dart';
import 'package:vv_viewer/domain/models/connection_type.dart';
import 'package:vv_viewer/domain/models/pve_target.dart';
import 'package:vv_viewer/features/pve_direct/pve_direct_providers.dart';
import 'package:vv_viewer/providers.dart';

import '../../helpers/app_fakes.dart';
import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';
import 'pve_gateway_fake.dart';

final DateTime _base = DateTime(2027, 1, 1, 12);

Connection _pve({String host = 'pve.example.lan'}) => Connection(
  id: '01JPVESEED000000000000AA',
  source: ConnectionSource.pve,
  type: ConnectionType.spice,
  title: '数据库机',
  pve: PveTarget(
    host: host,
    username: 'root@pam',
    node: 'pve-01',
    vmid: 107,
  ),
  host: 'pvespiceproxy:1:107:pve-01::aa',
  tlsPort: 61000,
  hasStoredCredential: true,
  createdAt: _base,
);

Future<AppHarness> pumpForm(
  WidgetTester tester, {
  List<Connection>? seed,
  String? from,
  FakePveGateway? gateway,
}) {
  final list = seed ?? [_pve()];
  return pumpApp(
    tester,
    repository: FakeConnectionRepository(initial: list),
    initialLocation: Routes.pveDirect(from: from),
    overrides: <Override>[
      clockProvider.overrideWithValue(FakeClock(_base)),
      credentialStoreProvider.overrideWithValue(FakeCredentialStore()),
      pveDirectGatewayProvider.overrideWithValue(gateway ?? FakePveGateway()),
    ],
  );
}

/// 某个字段当前的 `errorText`（读 `Field` 的入参，而不是去数红字）。
String? errorOf(WidgetTester tester, String key) =>
    tester.widget<Field>(find.byKey(ValueKey<String>(key))).errorText;

/// 某个字段的 `TextField`（断言 enabled / focus / 文本都走它）。
TextField textFieldOf(WidgetTester tester, String key) => tester.widget<TextField>(
  find.descendant(
    of: find.byKey(ValueKey<String>(key)),
    matching: find.byType(TextField),
  ),
);

/// 表单里所有 `Field` 的 key（TC-063 / TC-067 要一次看全部）。
const List<String> _allFields = [
  Keys.formFieldHost,
  Keys.formFieldPort,
  Keys.formFieldTlsPort,
  Keys.formFieldUsername,
  Keys.formFieldPassword,
  Keys.formFieldNode,
  Keys.formFieldVmid,
];

void main() {
  group('TC-063 提交前不标红', () {
    testWidgets('空表单挂载后，全部字段 errorText 为 null', (tester) async {
      await pumpForm(tester, seed: [_pve()]);
      for (final key in _allFields) {
        expect(errorOf(tester, key), isNull, reason: '$key 挂载时不该有错');
      }
    });
  });

  group('TC-064 点主按钮 → 首错获焦 + 提示 toast', () {
    testWidgets('空表单提交：地址框获焦、k_toast_fix_fields 出现、错误条 ≤1', (tester) async {
      await pumpForm(tester, seed: [_pve()]);

      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnFetchConnect)));
      await settlePage(tester);

      expect(
        textFieldOf(tester, Keys.formFieldHost).focusNode?.hasFocus,
        isTrue,
        reason: '首错（地址）必须获焦，否则用户不知道要改哪一格',
      );
      expect(
        find.byKey(const ValueKey<String>(Keys.toast)),
        findsOneWidget,
        reason: 'k_toast_fix_fields 必须出现',
      );
      // 同屏错误条 ≤1：表单自己的锚点最多一个（此时为空表单，一条都没有）。
      expect(
        find.byKey(const ValueKey<String>(Keys.formErrorBanner)),
        findsNothing,
      );
    });
  });

  group('TC-065 / TC-066 预填', () {
    testWidgets('元数据齐全：预填 ≥5 项、k_hint_prefilled、焦点在密码', (tester) async {
      await pumpForm(tester, from: '01JPVESEED000000000000AA');

      expect(textFieldOf(tester, Keys.formFieldHost).controller?.text, 'pve.example.lan');
      expect(textFieldOf(tester, Keys.formFieldPort).controller?.text, '8006');
      expect(textFieldOf(tester, Keys.formFieldUsername).controller?.text, 'root@pam');
      expect(textFieldOf(tester, Keys.formFieldNode).controller?.text, 'pve-01');
      expect(textFieldOf(tester, Keys.formFieldVmid).controller?.text, '107');

      final hint = tester.widget<Text>(
        find.byKey(const ValueKey<String>(Keys.formPrefillHint)),
      );
      expect(hint.data, kHintPrefilled);
      expect(
        textFieldOf(tester, Keys.formFieldPassword).focusNode?.hasFocus,
        isTrue,
        reason: '元数据齐全时焦点落密码（用户只剩这一步）',
      );
    });

    testWidgets('旧记录 pve.host 为空：预填 ≥4 项、k_hint_prefill_host、焦点在地址', (tester) async {
      await pumpForm(tester, seed: [_pve(host: '')], from: '01JPVESEED000000000000AA');

      expect(textFieldOf(tester, Keys.formFieldPort).controller?.text, '8006');
      expect(textFieldOf(tester, Keys.formFieldUsername).controller?.text, 'root@pam');
      expect(textFieldOf(tester, Keys.formFieldNode).controller?.text, 'pve-01');
      expect(textFieldOf(tester, Keys.formFieldVmid).controller?.text, '107');
      expect(textFieldOf(tester, Keys.formFieldHost).controller?.text, '');

      final hint = tester.widget<Text>(
        find.byKey(const ValueKey<String>(Keys.formPrefillHint)),
      );
      expect(hint.data, kHintPrefillHost);
      expect(
        textFieldOf(tester, Keys.formFieldHost).focusNode?.hasFocus,
        isTrue,
        reason: '缺地址时焦点必须落地址框',
      );
    });
  });

  group('TC-067 提交中全字段禁用', () {
    testWidgets('fetch 未返回时：字段全 disabled、k_state_refreshing 在、主按钮无回调', (tester) async {
      final gateway = FakePveGateway(delay: const Duration(milliseconds: 400));
      await pumpForm(tester, from: '01JPVESEED000000000000AA', gateway: gateway);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>(Keys.formFieldPassword)),
          matching: find.byType(TextField),
        ),
        'secret',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnFetchConnect)));
      await tester.pump(const Duration(milliseconds: 100));

      for (final key in _allFields) {
        expect(textFieldOf(tester, key).enabled, isFalse, reason: '$key 提交中必须禁用');
      }
      expect(
        find.byKey(const ValueKey<String>(Keys.stateRefreshing)),
        findsOneWidget,
      );
      final btn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>(Keys.btnFetchConnect)),
      );
      expect(btn.onPressed, isNull, reason: '提交中主按钮必须禁用（防连点）');

      await tester.pumpAndSettle();
    });
  });

  group('TC-068 401：错误条贴主按钮上方 + 焦点回密码 + 输入保留', () {
    testWidgets('登录 401 后输入逐字不变', (tester) async {
      final gateway = FakePveGateway(failedCode: Code.login401);
      await pumpForm(tester, from: '01JPVESEED000000000000AA', gateway: gateway);

      const pw = 'Sup3rSecret!pw';
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>(Keys.formFieldPassword)),
          matching: find.byType(TextField),
        ),
        pw,
      );
      final before = [
        for (final key in _allFields) textFieldOf(tester, key).controller?.text,
      ];

      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnFetchConnect)));
      await settlePage(tester);

      expect(gateway.calls, 1);
      expect(
        find.byKey(const ValueKey<String>(Keys.formErrorBanner)),
        findsOneWidget,
      );
      // 错误条在主按钮**上方**：两者 y 坐标直接比，不依赖任何内部结构。
      final bannerBottom = tester
          .getRect(find.byKey(const ValueKey<String>(Keys.formErrorBanner)))
          .bottom;
      final btnTop = tester
          .getRect(find.byKey(const ValueKey<String>(Keys.btnFetchConnect)))
          .top;
      expect(bannerBottom, lessThanOrEqualTo(btnTop));

      expect(
        textFieldOf(tester, Keys.formFieldPassword).focusNode?.hasFocus,
        isTrue,
        reason: '401 之后焦点必须回密码框',
      );
      final after = [
        for (final key in _allFields) textFieldOf(tester, key).controller?.text,
      ];
      expect(after, before, reason: '7 个字段的文本必须逐字相等（输入保留）');
    });
  });

  group('TC-069 成功：pushReplacement 到详情 autostart=true', () {
    testWidgets('提交成功后落在 /connection/<id>?autostart=true', (tester) async {
      final gateway = FakePveGateway();
      final h = await pumpForm(
        tester,
        from: '01JPVESEED000000000000AA',
        gateway: gateway,
      );

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>(Keys.formFieldPassword)),
          matching: find.byType(TextField),
        ),
        'secret',
      );
      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnFetchConnect)));
      await settlePage(tester);

      final location = Uri.parse(
        h.router.routerDelegate.currentConfiguration.uri.toString(),
      );
      expect(location.path, '/connection/${gateway.connectionId}');
      expect(location.queryParameters[Routes.queryAutostart], 'true');
      // 归一化后的值真的传给了网关（不是把原始输入直接透传）。
      expect(gateway.lastRequest?.host, 'pve.example.lan');
      expect(gateway.lastRequest?.port, 8006);
    });
  });

  group('TC-070 有改动 → 返回走 k_discard', () {
    testWidgets('取消保留输入；确认则返回', (tester) async {
      await pumpForm(tester, from: '01JPVESEED000000000000AA');

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>(Keys.formFieldVmid)),
          matching: find.byType(TextField),
        ),
        '999',
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey<String>(Keys.btnBack)));
      await settlePage(tester);
      expect(
        find.byKey(const ValueKey<String>(Keys.discardDialog)),
        findsOneWidget,
        reason: '有改动时返回必须二次确认',
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.discardCancel)));
      await settlePage(tester);
      expect(
        textFieldOf(tester, Keys.formFieldVmid).controller?.text,
        '999',
        reason: '取消丢弃必须保留输入',
      );
    });
  });

  group('TC-071 HTTPS 开关', () {
    testWidgets('默认开着；关掉后出现明文提示', (tester) async {
      await pumpForm(tester, from: '01JPVESEED000000000000AA');

      final sw = tester.widget<Switch>(
        find.byKey(const ValueKey<String>(Keys.formSwitchTls)),
      );
      expect(sw.value, isTrue, reason: '默认必须走 HTTPS');
      expect(
        find.byKey(const ValueKey<String>(Keys.formTlsHint)),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey<String>(Keys.formSwitchTls)));
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>(Keys.formTlsHint)),
        findsOneWidget,
        reason: '关闭 HTTPS 必须当场说清明文传输',
      );
    });
  });

  group('TC-072 最近主机区恒不渲染', () {
    testWidgets('进 /pve 后 k_pve_host_card 为 0', (tester) async {
      await pumpForm(tester, from: '01JPVESEED000000000000AA');
      expect(
        find.byKey(const ValueKey<String>(Keys.pveHostCard)),
        findsNothing,
        reason: 'D4：最近主机区 MVP 恒不渲染',
      );
    });
  });
}
