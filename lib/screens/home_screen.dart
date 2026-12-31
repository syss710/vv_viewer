import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:file_picker/file_picker.dart';

import '../models/connection_type.dart';
import '../models/vv_connection.dart';
import '../parsers/vv_parser.dart';
import '../providers.dart';
import '../services/app_logger.dart';
import '../services/pve_spice_service.dart';
import '../widgets/connection_edit_dialog.dart';
import 'connection_list_screen.dart';
import 'pve_spice_screen.dart';
import 'viewer_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  List<VVConnection> _connections = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadConnections();
  }

  Future<void> _loadConnections() async {
    final storage = ref.read(storageServiceProvider);
    final list = await storage.loadConnections();
    list.sort((a, b) {
      final aTime = a.lastUsed;
      final bTime = b.lastUsed;
      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      return bTime.compareTo(aTime);
    });
    if (!mounted) return;
    setState(() {
      _connections = list;
      _isLoading = false;
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// 连接一条历史记录
  Future<void> _connect(VVConnection connection) async {
    final ticket = PveSpiceService.ticketOf(connection);

    // PVE spiceproxy tickets are short-lived and a spice:// URL never carries the full
    // proxy/tls-port info, so always go through the PVE ticket refresh flow.
    if (ticket != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PveSpiceScreen(connection: connection),
        ),
      );
      await _loadConnections();
      return;
    }

    await ref.read(storageServiceProvider).saveConnection(connection);
    await _loadConnections();
    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ViewerScreen(connection: connection),
      ),
    );
    await _loadConnections();
  }

  /// 手动新增一条连接
  Future<void> _addConnection() async {
    final created = await ConnectionEditDialog.show(context);
    if (created == null) return;

    await ref.read(storageServiceProvider).saveConnection(created);
    await _loadConnections();
    _snack('已保存「${created.displayTitle}」');
  }

  Future<void> _editConnection(VVConnection connection) async {
    final updated =
        await ConnectionEditDialog.show(context, initial: connection);
    if (updated == null) return;

    await ref.read(storageServiceProvider).replaceConnection(connection, updated);
    await _loadConnections();
    _snack('已更新「${updated.displayTitle}」');
  }

  Future<void> _deleteConnection(VVConnection connection) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除连接'),
        content: Text('确定要删除「${connection.displayTitle}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref.read(storageServiceProvider).deleteConnection(connection);
    await _loadConnections();
    _snack('已删除');
  }

  Future<void> _pickFile() async {
    final context = this.context;
    final storage = ref.read(storageServiceProvider);

    try {
      FilePickerResult? result;
      try {
        // 先尝试使用 custom 类型
        result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['vv'],
          withData: true,
        );
      } catch (e) {
        // 如果 custom 类型失败，回退到 any 类型
        try {
          result = await FilePicker.platform.pickFiles(
            type: FileType.any,
            withData: true,
          );
        } catch (e2) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('选择文件时出错: $e2')),
            );
          }
          return;
        }
      }

      if (result == null) {
        return;
      }

      if (result.files.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('未选择文件')),
          );
        }
        return;
      }

      final file = result.files.first;

      // 验证文件扩展名 - 支持 .vv 以及 .vv (1) 这种格式
      final fileName = file.name.toLowerCase();
      if (!fileName.contains('.vv')) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('请选择 .vv 格式的文件')),
          );
        }
        return;
      }

      // file.path 是文件系统路径，可以传递给 ViewerScreen 用于内嵌 SPICE
      final filePath = file.path;
      late VVConnection connection;

      if (file.bytes != null) {
        // 有文件内容（内存读取），直接解析
        final content = String.fromCharCodes(file.bytes!);
        try {
          connection = VVParser.parse(content);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('解析文件失败: $e')),
            );
          }
          return;
        }
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('无法读取文件内容')),
          );
        }
        return;
      }

      if (context.mounted) {
        await storage.saveConnection(connection);
        await _loadConnections();

        if (connection.isValid) {
          if (context.mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ViewerScreen(
                  connection: connection,
                  filePath: filePath,
                ),
              ),
            );
          }
        } else {
          if (context.mounted) {
            final missingParts = <String>[];
            if (connection.host == null || connection.host!.isEmpty) {
              missingParts.add('host');
            }
            if (connection.port == null && connection.tlsPort == null) {
              missingParts.add('port/tls-port');
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('连接信息不完整，缺少: ${missingParts.join(', ')}'),
                duration: const Duration(seconds: 5),
              ),
            );
          }
        }
      }
    } catch (e) {
      AppLogger.error(LogTags.connection, 'pick file failed', e);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('VV Viewer'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_link),
            tooltip: '手动新增连接',
            onPressed: _addConnection,
          ),
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: '连接历史',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ConnectionListScreen(),
                ),
              );
              await _loadConnections();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildHeader(),
          const Divider(height: 1),
          Expanded(child: _buildHistory()),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'pve',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const PveSpiceScreen(),
                ),
              );
              await _loadConnections();
            },
            icon: const Icon(Icons.cloud_sync),
            label: const Text('从 PVE 直连'),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'vv',
            onPressed: _pickFile,
            icon: const Icon(Icons.file_open),
            label: const Text('打开 .vv 文件'),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(
        children: [
          Icon(Icons.dvr, size: 40, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('连接历史', style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  '.vv 票据仅 40 秒有效，长时间后请用「从 PVE 直连」',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistory() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_connections.isEmpty) {
      final theme = Theme.of(context);
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.link_off, size: 64, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text('还没有历史连接', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '打开 .vv 文件或在上方新增一条',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 160),
      itemCount: _connections.length,
      itemBuilder: (context, index) =>
          _buildHistoryTile(_connections[index]),
    );
  }

  Widget _buildHistoryTile(VVConnection connection) {
    final theme = Theme.of(context);
    final ticket = PveSpiceService.ticketOf(connection);
    final needsPveRefresh = ticket != null && ticket.isExpired;

    // PVE 连接的 host 是票据串，直接展示没意义，换成「节点 · VM」
    final proxy = PveSpiceService.parseProxy(connection.proxy);
    final String targetText;
    if (ticket != null) {
      targetText = '${ticket.node} · VM ${ticket.vmid}'
          '${proxy != null ? ' · 经 ${proxy.host}' : ''}';
    } else {
      targetText =
          '${connection.host ?? '未填写主机'}:${connection.effectivePort ?? '-'}';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          connection.type == ConnectionType.vnc ? Icons.computer : Icons.dvr,
          color: theme.colorScheme.primary,
        ),
        title: Text(connection.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${connection.type.displayName} • $targetText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (needsPveRefresh)
              Text(
                '票据已过期，点按将从 PVE 现取票据',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.error,
                ),
              )
            else if (connection.lastUsed != null)
              Text(
                '上次使用: ${_formatDateTime(connection.lastUsed!)}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          tooltip: '更多',
          onSelected: (value) {
            if (value == 'edit') {
              _editConnection(connection);
            } else if (value == 'delete') {
              _deleteConnection(connection);
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'edit',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.edit_outlined),
                title: Text('编辑'),
              ),
            ),
            PopupMenuItem(
              value: 'delete',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.delete_outline, color: theme.colorScheme.error),
                title: Text(
                  '删除',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
          ],
        ),
        onTap: () => _connect(connection),
      ),
    );
  }

  String _formatDateTime(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}/${two(date.month)}/${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}';
  }
}
