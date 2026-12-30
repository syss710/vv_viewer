import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vv_viewer/models/connection_type.dart';
import 'package:vv_viewer/models/vv_connection.dart';
import 'package:vv_viewer/screens/pve_spice_screen.dart';

const _pveConnection = VVConnection(
  type: ConnectionType.spice,
  host: 'pvespiceproxy:687ea156:107:pve:61000::'
      'fedcba9876543210fedcba9876543210fedcba98',
  tlsPort: 61000,
  proxy: 'http://192.168.1.10:3128',
  title: 'VM 107 - win10-Streamline07',
);

Future<void> _pump(WidgetTester tester, {VVConnection? connection}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(home: PveSpiceScreen(connection: connection)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('空态下渲染表单与说明卡片', (tester) async {
    await _pump(tester);

    expect(find.text('从 PVE 获取 SPICE 连接'), findsOneWidget);
    expect(find.text('为什么要从 PVE 现取票据'), findsOneWidget);
    expect(find.text('获取票据并连接'), findsOneWidget);
  });

  testWidgets('从 .vv 进来时预填节点 / VM ID / 代理', (tester) async {
    await _pump(tester, connection: _pveConnection);

    // 节点、VM ID 由票据解析得到；代理地址取 proxy 字段
    expect(find.widgetWithText(TextFormField, 'pve'), findsWidgets);
    expect(find.text('192.168.1.10'), findsWidgets);
    // 原票据已过期，说明卡片要提示出来
    expect(find.textContaining('票据已过期'), findsOneWidget);
  });

  testWidgets('必填项为空时给出校验提示', (tester) async {
    await _pump(tester);

    // 表单较长，按钮可能在屏幕外，先滚到可见
    await tester.ensureVisible(find.text('获取票据并连接'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('获取票据并连接'));
    await tester.pumpAndSettle();

    expect(find.text('请填写 PVE 地址'), findsOneWidget);
    expect(find.text('请填写密码'), findsOneWidget);
  });
}
