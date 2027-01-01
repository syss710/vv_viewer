import 'package:flutter/material.dart';

import '../models/connection_type.dart';
import '../models/vv_connection.dart';
import '../services/app_logger.dart';
import '../services/pve_spice_service.dart';

// RED-TEST (临时，红色验收用，勿入库)
final _redProbe = Colors.red;

/// 手动新增 / 编辑一条连接记录
///
/// [initial] 为空时是"新增"，否则是编辑。
class ConnectionEditDialog extends StatefulWidget {
  final VVConnection? initial;

  const ConnectionEditDialog({super.key, this.initial});

  /// 便捷入口：返回编辑后的连接；用户取消时为 null
  static Future<VVConnection?> show(
    BuildContext context, {
    VVConnection? initial,
  }) {
    return showDialog<VVConnection>(
      context: context,
      builder: (context) => ConnectionEditDialog(initial: initial),
    );
  }

  @override
  State<ConnectionEditDialog> createState() => _ConnectionEditDialogState();
}

class _ConnectionEditDialogState extends State<ConnectionEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _tlsPortController;
  late final TextEditingController _proxyController;
  late final TextEditingController _passwordController;
  late ConnectionType _type;
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _type = initial?.type == ConnectionType.vnc
        ? ConnectionType.vnc
        : ConnectionType.spice;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _hostController = TextEditingController(text: initial?.host ?? '');
    _portController =
        TextEditingController(text: initial?.port?.toString() ?? '');
    _tlsPortController =
        TextEditingController(text: initial?.tlsPort?.toString() ?? '');
    _proxyController = TextEditingController(text: initial?.proxy ?? '');
    _passwordController = TextEditingController(text: initial?.password ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _tlsPortController.dispose();
    _proxyController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final initial = widget.initial;
    final port = int.tryParse(_portController.text.trim());
    final tlsPort = int.tryParse(_tlsPortController.text.trim());
    final host = _hostController.text.trim();
    final proxy = _proxyController.text.trim();
    final password = _passwordController.text;
    final title = _titleController.text.trim();

    final connection = VVConnection(
      type: _type,
      host: host.isEmpty ? null : host,
      port: port,
      tlsPort: tlsPort,
      proxy: proxy.isEmpty ? null : proxy,
      password: password.isEmpty ? null : password,
      title: title.isEmpty ? null : title,
      fullscreen: initial?.fullscreen ?? false,
      enableUsbredir: initial?.enableUsbredir,
      enableSmartcard: initial?.enableSmartcard,
      enableAudio: initial?.enableAudio,
      deleteThisFile: initial?.deleteThisFile,
      // 手动改动后原来的 .vv 内容不再对应，清掉避免误判
      rawContent: null,
      lastUsed: initial?.lastUsed,
    );

    AppLogger.info(
      LogTags.connection,
      'connection ${initial == null ? 'created' : 'edited'}: ${connection.displayTitle}',
    );
    Navigator.pop(context, connection);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initial != null;

    return AlertDialog(
      title: Text(isEdit ? '编辑连接' : '新增连接'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: '名称（可选）',
                    hintText: 'VM 107 - win10',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ConnectionType>(
                  initialValue: _type,
                  decoration: const InputDecoration(labelText: '类型'),
                  items: const [
                    DropdownMenuItem(
                      value: ConnectionType.spice,
                      child: Text('SPICE'),
                    ),
                    DropdownMenuItem(
                      value: ConnectionType.vnc,
                      child: Text('VNC'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _type = value);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _hostController,
                  decoration: const InputDecoration(
                    labelText: '主机地址',
                    hintText: '192.168.1.20',
                  ),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) ? '请填写主机地址' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _portController,
                        decoration: const InputDecoration(labelText: '端口'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _tlsPortController,
                        decoration: const InputDecoration(labelText: 'TLS 端口'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FormField<void>(
                  validator: (_) {
                    final port = int.tryParse(_portController.text.trim());
                    final tlsPort = int.tryParse(_tlsPortController.text.trim());
                    if (port == null && tlsPort == null) {
                      return '端口与 TLS 端口至少填一个';
                    }
                    return null;
                  },
                  builder: (state) => state.hasError
                      ? Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              state.errorText!,
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _proxyController,
                  decoration: InputDecoration(
                    labelText: '代理（可选）',
                    hintText: 'http://192.168.1.10:3128',
                    helperText: _proxyHint(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordController,
                  obscureText: !_showPassword,
                  decoration: InputDecoration(
                    labelText: '密码（可选）',
                    suffixIcon: IconButton(
                      icon: Icon(
                        _showPassword ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                    ),
                  ),
                ),
                if (isEdit && PveSpiceService.parseTicket(widget.initial!.host) != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    '提示：PVE 票据只活 40 秒，保存的历史链接无法直接用旧票据连接，'
                    '建议连接时走「从 PVE 直连」。',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }

  String? _proxyHint() {
    final proxy = PveSpiceService.parseProxy(_proxyController.text);
    if (proxy == null) return null;
    return '代理 ${proxy.host}:${proxy.port}';
  }
}
