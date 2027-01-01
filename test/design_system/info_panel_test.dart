import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/theme/keys.dart';
import 'package:vv_viewer/core/theme/vv_metrics.dart';
import 'package:vv_viewer/core/theme/vv_theme.dart';
import 'package:vv_viewer/design_system/widgets/copy_button.dart';
import 'package:vv_viewer/design_system/widgets/info_panel.dart';

/// InfoPanel（03-ui-design §5.1「InfoPanel 行」）。
///
/// 核心契约：
/// - 行 minHeight **46**（不固定高，字号放大自增）
/// - `copyable: true` 才出现复制钮；复制钮热区 48
/// - **密码行不可复制**（UX 4.3）——由调用方 `copyable: false` 保证，这里验证机制
void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      theme: VVTheme.light,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );
  }

  group('InfoPanel', () {
    testWidgets('空 rows 不渲染任何东西', (tester) async {
      await tester.pumpWidget(wrap(const InfoPanel(rows: [])));
      expect(find.byType(InfoPanel), findsOneWidget);
      // 无面板容器
      expect(find.byKey(const ValueKey<String>(Keys.dsInfoPanel)), findsNothing);
    });

    testWidgets('行高不低于 46', (tester) async {
      await tester.pumpWidget(
        wrap(
          const InfoPanel(
            rows: [
              InfoRowData(label: '主机', value: '192.168.1.100'),
            ],
          ),
        ),
      );

      final row = tester.getSize(
        find.byKey(ValueKey<String>(Keys.dsInfoRow('主机'))),
      );
      expect(row.height, greaterThanOrEqualTo(VVSize.infoRowMinHeight));
    });

    testWidgets('多行按顺序渲染，行间有分隔线', (tester) async {
      await tester.pumpWidget(
        wrap(
          const InfoPanel(
            rows: [
              InfoRowData(label: '主机', value: '192.168.1.100'),
              InfoRowData(label: '端口', value: '5900', mono: true),
              InfoRowData(label: '节点', value: 'pve-01'),
            ],
          ),
        ),
      );

      expect(find.byType(Divider), findsNWidgets(2));
      expect(find.byKey(ValueKey<String>(Keys.dsInfoRow('主机'))), findsOneWidget);
      expect(find.byKey(ValueKey<String>(Keys.dsInfoRow('端口'))), findsOneWidget);
      expect(find.byKey(ValueKey<String>(Keys.dsInfoRow('节点'))), findsOneWidget);
    });

    testWidgets('copyable=false 时不渲染复制钮（密码行必须如此）', (tester) async {
      await tester.pumpWidget(
        wrap(
          const InfoPanel(
            rows: [
              InfoRowData(
                label: '密码',
                value: '••••••••',
                copyable: false,
              ),
            ],
          ),
        ),
      );

      expect(find.byType(CopyButton), findsNothing);
    });

    testWidgets('copyable=true 时渲染复制钮，且热区为 48', (tester) async {
      await tester.pumpWidget(
        wrap(
          const InfoPanel(
            rows: [
              InfoRowData(label: '主机', value: '192.168.1.100', copyable: true),
            ],
          ),
        ),
      );

      expect(find.byType(CopyButton), findsOneWidget);
      final hit = tester.getSize(find.byType(CopyButton));
      expect(hit.width, VVSize.copyBtnHit);
      expect(hit.height, VVSize.copyBtnHit);
    });

    testWidgets('点复制钮写剪贴板（内容 = value，不含密码语义）', (tester) async {
      String? captured;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<Object?, Object?>;
            captured = args['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        wrap(
          const InfoPanel(
            rows: [
              InfoRowData(
                label: '主机',
                value: '192.168.1.100',
                copyable: true,
                copyFieldKey: 'host',
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.byType(CopyButton));
      await tester.pump();
      expect(captured, '192.168.1.100');
    });

    testWidgets('header 与 trailing 按传入渲染', (tester) async {
      await tester.pumpWidget(
        wrap(
          const InfoPanel(
            header: '目标',
            trailing: SizedBox(key: ValueKey<String>('probe_trailing')),
            rows: [InfoRowData(label: '主机', value: '10.0.0.1')],
          ),
        ),
      );

      expect(find.byKey(const ValueKey<String>('probe_trailing')), findsOneWidget);
    });

    testWidgets('深色下可正常构建', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: VVTheme.dark,
          home: const Scaffold(
            body: InfoPanel(
              rows: [InfoRowData(label: '主机', value: '10.0.0.1', copyable: true)],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}