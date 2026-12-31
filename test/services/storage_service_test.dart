import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vv_viewer/services/storage_service.dart';
import 'package:vv_viewer/models/vv_connection.dart';
import 'package:vv_viewer/models/connection_type.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StorageService', () {
    late StorageService storageService;
    late SharedPreferences prefs;

    setUp(() async {
      storageService = StorageService();
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    group('PVE 连接身份去重', () {
      const pveA = VVConnection(
        type: ConnectionType.spice,
        host: 'pvespiceproxy:687ea156:42:node1:61000::'
            'fedcba9876543210fedcba9876543210fedcba98',
        tlsPort: 61000,
        title: 'VM 42',
      );
      const pveB = VVConnection(
        type: ConnectionType.spice,
        host: 'pvespiceproxy:687eb000:42:node1:61000::'
            '1111111111111111111111111111111111111111',
        tlsPort: 61000,
        title: 'VM 42',
      );

      test('同一个 VM 的不同票据算同一个连接', () {
        expect(
          StorageService.identityKey(pveA),
          StorageService.identityKey(pveB),
        );
        expect(StorageService.identityKey(pveA), 'pve:node1:42');
      });

      test('普通主机按 host/port 区分', () {
        const a = VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.20',
          port: 5900,
        );
        const b = VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.21',
          port: 5900,
        );
        expect(StorageService.identityKey(a), isNot(StorageService.identityKey(b)));
      });

      test('重复保存同一 VM 不会堆多条记录', () async {
        await storageService.saveConnection(pveA);
        await storageService.saveConnection(pveB);

        final list = await storageService.loadConnections();
        expect(list, hasLength(1));
        expect(list.single.host, pveB.host);
      });

      test('历史遗留的重复记录在读取时被清理', () async {
        const plain = VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.20',
          port: 5900,
          title: 'dup',
        );
        final older = plain.copyWith(lastUsed: DateTime(2026, 1, 1));
        final newer = plain.copyWith(lastUsed: DateTime(2026, 6, 1));

        SharedPreferences.setMockInitialValues({
          'connections': [
            older.toJsonString(),
            newer.toJsonString(),
          ],
        });

        final list = await StorageService().loadConnections();
        expect(list, hasLength(1));
        expect(list.single.lastUsed, DateTime(2026, 6, 1));
      });
    });

    group('saveConnection', () {
      test('should save new connection to preferences', () async {
        final connection = const VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.100',
          port: 5900,
          title: 'Test VM',
        );

        await storageService.saveConnection(connection);

        final saved = prefs.getStringList('connections');
        expect(saved, isNotNull);
        expect(saved!.length, 1);
        expect(saved[0], contains('192.168.1.100'));
      });

      test('should update existing connection if host and port match', () async {
        SharedPreferences.setMockInitialValues({
          'connections': [
            '{"type":"spice","host":"192.168.1.100","port":5900,"title":"Old Title"}',
          ],
        });
        prefs = await SharedPreferences.getInstance();

        final connection = const VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.100',
          port: 5900,
          title: 'New Title',
        );

        await storageService.saveConnection(connection);

        final saved = prefs.getStringList('connections');
        expect(saved!.length, 1);
        expect(saved[0], contains('New Title'));
      });

      test('should add new connection if host or port differs', () async {
        SharedPreferences.setMockInitialValues({
          'connections': [
            '{"type":"spice","host":"192.168.1.100","port":5900}',
          ],
        });
        prefs = await SharedPreferences.getInstance();

        final connection = const VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.101',
          port: 5900,
        );

        await storageService.saveConnection(connection);

        final saved = prefs.getStringList('connections');
        expect(saved!.length, 2);
      });

      test('should update last_connection when saving', () async {
        SharedPreferences.setMockInitialValues({});
        prefs = await SharedPreferences.getInstance();

        final connection = const VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.100',
          port: 5900,
        );

        await storageService.saveConnection(connection);

        final lastConnection = prefs.getString('last_connection');
        expect(lastConnection, isNotNull);
        expect(lastConnection, contains('192.168.1.100'));
      });
    });

    group('loadConnections', () {
      test('should return empty list when no connections saved', () async {
        SharedPreferences.setMockInitialValues({});
        prefs = await SharedPreferences.getInstance();

        final result = await storageService.loadConnections();

        expect(result, isEmpty);
      });

      test('should load saved connections', () async {
        SharedPreferences.setMockInitialValues({
          'connections': [
            '{"type":"spice","host":"192.168.1.100","port":5900}',
            '{"type":"vnc","host":"192.168.1.101","port":5901}',
          ],
        });
        prefs = await SharedPreferences.getInstance();

        final result = await storageService.loadConnections();

        expect(result.length, 2);
        expect(result[0].host, '192.168.1.100');
        expect(result[1].type, ConnectionType.vnc);
      });
    });

    group('loadLastConnection', () {
      test('should return null when no last connection saved', () async {
        SharedPreferences.setMockInitialValues({});
        prefs = await SharedPreferences.getInstance();

        final result = await storageService.loadLastConnection();

        expect(result, isNull);
      });

      test('should return last saved connection', () async {
        SharedPreferences.setMockInitialValues({
          'last_connection': '{"type":"spice","host":"192.168.1.100","port":5900}',
        });
        prefs = await SharedPreferences.getInstance();

        final result = await storageService.loadLastConnection();

        expect(result, isNotNull);
        expect(result!.host, '192.168.1.100');
      });
    });

    group('deleteConnection', () {
      test('should remove connection by host and port', () async {
        SharedPreferences.setMockInitialValues({
          'connections': [
            '{"type":"spice","host":"192.168.1.100","port":5900}',
            '{"type":"spice","host":"192.168.1.101","port":5901}',
          ],
        });
        prefs = await SharedPreferences.getInstance();

        final connectionToDelete = const VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.100',
          port: 5900,
        );

        await storageService.deleteConnection(connectionToDelete);

        final saved = prefs.getStringList('connections');
        expect(saved!.length, 1);
        expect(saved[0], contains('192.168.1.101'));
      });

      test('should remove connection by rawContent match', () async {
        SharedPreferences.setMockInitialValues({
          'connections': [
            '{"type":"spice","host":"192.168.1.100","port":5900,"rawContent":"abc123"}',
            '{"type":"spice","host":"192.168.1.101","port":5901,"rawContent":"def456"}',
          ],
        });
        prefs = await SharedPreferences.getInstance();

        final connectionToDelete = const VVConnection(
          type: ConnectionType.spice,
          host: '192.168.1.100',
          port: 5900,
          rawContent: 'abc123',
        );

        await storageService.deleteConnection(connectionToDelete);

        final saved = prefs.getStringList('connections');
        expect(saved!.length, 1);
        expect(saved[0], contains('192.168.1.101'));
      });
    });
  });
}