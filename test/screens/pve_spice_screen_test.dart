import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/models/connection_type.dart';
import 'package:vv_viewer/models/vv_connection.dart';
import 'package:vv_viewer/screens/pve_spice_screen.dart';

const _pveConnection = VVConnection(
  type: ConnectionType.spice,
  host: 'pvespiceproxy:687ea156:42:node1:61000::'
      'fedcba9876543210fedcba9876543210fedcba98',
  tlsPort: 61000,
  proxy: 'http://192.168.1.10:3128',
  title: 'VM 42 - win10-demo',
);

Future<void> _pump(WidgetTester tester, {VVConnection? connection}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(home: PveSpiceScreen(connection: connection)),
    ),
  );
  await tester.pumpAndSettle();
}

/// 输入框里真正的文字（`EditableText.controller.text`）。
///
/// 为什么不用 `find.text`：那只证明「屏上某处有这段字」，分不清是预填值、
/// hintText 还是说明卡正文——旧用例按文案搜 '192.168.1.10' 时同时会命中
/// 主机框、代理框和 hintText，`findsWidgets` 恒真，等于没断言。
/// key 落在 `TextFormField` 上，向下取第一个 `EditableText` 才是实际内容。
String _fieldText(WidgetTester tester, String key) {
  final editable = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(EditableText),
  );
  expect(editable, findsOneWidget, reason: '$key 下应恰有一个 EditableText');
  return tester.widget<EditableText>(editable).controller.text;
}

/// 输入框当前显示的校验错误文案；未处于校验失败态时为 null。
///
/// Flutter 把 `validator` 的返回值渲染成输入框 decoration 的 `errorText`，
/// 这里从该输入框的 `TextField` 取 decoration 读回，而不是按文案搜屏。
String? _fieldError(WidgetTester tester, String key) {
  final textField = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(TextField),
  );
  expect(textField, findsOneWidget, reason: '$key 下应恰有一个 TextField');
  return tester.widget<TextField>(textField).decoration?.errorText;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('空态下渲染表单与说明卡片', (tester) async {
    await _pump(tester);

    // 页面标题 / 说明卡 / 底部主按钮三点就位 = 空态表单可用
    expect(find.byKey(const Key(Keys.pvePageTitle)), findsOneWidget);
    expect(find.byKey(const Key(Keys.pveExplainCard)), findsOneWidget);
    expect(find.byKey(const Key(Keys.btnFetchConnect)), findsOneWidget);

    // 空态不该出现票据提示（没有 .vv 就没有票据可谈）
    expect(find.byKey(const Key(Keys.pveTicketNotice)), findsNothing);
  });

  testWidgets('从 .vv 进来时预填节点 / VM ID / 代理', (tester) async {
    await _pump(tester, connection: _pveConnection);

    // 节点、VM ID 来自票据解析；代理地址取 proxy 字段。
    // 断言的是「输入框里的值」，不是「屏上有这段字」。
    expect(_fieldText(tester, Keys.formFieldNode), 'node1');
    expect(_fieldText(tester, Keys.formFieldVmid), '42');
    expect(_fieldText(tester, Keys.formFieldProxy), '192.168.1.10');

    // 原票据已过期，说明卡里要出那条提示
    expect(find.byKey(const Key(Keys.pveTicketNotice)), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key(Keys.pveTicketNotice))).data,
      contains('已过期'),
    );
  });

  testWidgets('必填项为空时给出校验提示', (tester) async {
    await _pump(tester);

    // 表单较长，按钮可能在屏幕外，先滚到可见
    final connectButton = find.byKey(const Key(Keys.btnFetchConnect));
    await tester.ensureVisible(connectButton);
    await tester.pumpAndSettle();
    await tester.tap(connectButton);
    await tester.pumpAndSettle();

    // 校验失败的证据 = 对应输入框真的挂上了 errorText，且是哪个框说清楚。
    expect(_fieldError(tester, Keys.formFieldHost), isNotNull);
    expect(_fieldError(tester, Keys.formFieldPassword), isNotNull);
    // 反向：未失效的框不该挂错误，避免「全表单一律报错」也算通过
    expect(_fieldError(tester, Keys.formFieldNode), isNull);
  });
}