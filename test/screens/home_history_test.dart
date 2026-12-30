import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vv_viewer/models/connection_type.dart';
import 'package:vv_viewer/models/vv_connection.dart';
import 'package:vv_viewer/providers.dart';
import 'package:vv_viewer/screens/home_screen.dart';
import 'package:vv_viewer/services/storage_service.dart';

class _RecordingStorage extends StorageService {
  _RecordingStorage(this.connections);

  List<VVConnection> connections;
  final List<VVConnection> deleted = [];
  final List<VVConnection> saved = [];

  @override
  Future<List<VVConnection>> loadConnections() async => List.of(connections);

  @override
  Future<void> saveConnection(VVConnection connection) async {
    saved.add(connection);
    connections = [...connections, connection];
  }

  @override
  Future<void> deleteConnection(VVConnection connection) async {
    deleted.add(connection);
    connections = connections
        .where((c) => c.host != connection.host || c.port != connection.port)
        .toList();
  }

  @override
  Future<void> replaceConnection(
    VVConnection original,
    VVConnection updated,
  ) async {
    connections = [updated];
  }
}

const _spiceConnection = VVConnection(
  type: ConnectionType.spice,
  host: '192.168.1.20',
  port: 5900,
  title: 'VM 100 - test',
);

const _pveConnection = VVConnection(
  type: ConnectionType.spice,
  host: 'pvespiceproxy:687ea156:107:pve:61000::'
      'fedcba9876543210fedcba9876543210fedcba98',
  tlsPort: 61000,
  proxy: 'http://192.168.1.10:3128',
  title: 'VM 107 - win10',
);

Future<_RecordingStorage> _pumpHome(
  WidgetTester tester, {
  List<VVConnection>? connections,
}) async {
  final storage = _RecordingStorage(connections ?? [_spiceConnection]);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [storageServiceProvider.overrideWithValue(storage)],
      child: const MaterialApp(home: HomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return storage;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('主页显示历史连接条目', (tester) async {
    await _pumpHome(tester);

    expect(find.text('连接历史'), findsOneWidget);
    expect(find.text('VM 100 - test'), findsOneWidget);
    expect(find.textContaining('SPICE • 192.168.1.20:5900'), findsOneWidget);
  });

  testWidgets('没有历史时显示空状态', (tester) async {
    await _pumpHome(tester, connections: []);

    expect(find.text('还没有历史连接'), findsOneWidget);
  });

  testWidgets('PVE 条目提示票据过期', (tester) async {
    await _pumpHome(tester, connections: [_pveConnection]);

    expect(find.text('票据已过期，点按将从 PVE 现取票据'), findsOneWidget);
  });

  testWidgets('条目菜单可以编辑和删除', (tester) async {
    await _pumpHome(tester);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
  });

  testWidgets('删除条目需要确认并调用存储', (tester) async {
    final storage = await _pumpHome(tester);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(find.text('删除连接'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();

    expect(storage.deleted, hasLength(1));
    expect(storage.deleted.single.host, '192.168.1.20');
    expect(find.text('还没有历史连接'), findsOneWidget);
  });

  testWidgets('编辑条目会写入存储', (tester) async {
    final storage = await _pumpHome(tester);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    expect(find.text('编辑连接'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'VM 100 - test'),
      'VM 100 - renamed',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(storage.connections.single.title, 'VM 100 - renamed');
  });

  testWidgets('可以手动新增连接', (tester) async {
    final storage = await _pumpHome(tester, connections: []);

    await tester.tap(find.byIcon(Icons.add_link));
    await tester.pumpAndSettle();

    expect(find.text('新增连接'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, '192.168.1.20'),
      '10.0.0.5',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, '端口'),
      '5901',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(storage.saved, hasLength(1));
    expect(storage.saved.single.host, '10.0.0.5');
    expect(storage.saved.single.port, 5901);
  });
}
