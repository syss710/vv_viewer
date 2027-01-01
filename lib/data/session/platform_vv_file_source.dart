/// `.vv` 读取端口的平台实现（`content://` / `file://` / 裸路径 + 文件选择器）。
///
/// 分层的意义：`VvFileSource` 是 domain 端口，`lib/features/` 只认接口，
/// **不 import 本文件**（G7 / L1）。实现里出现的一切平台细节
/// （`File`、`ContentResolver`、文件选择器）都收敛在这里。
///
/// 与原生侧的边界：`content://` 转真实路径走已存在的
/// `SpiceChannel.resolveContentUri`（Android `ContentResolver` 那一侧早就
/// 有实现），所以本 PR **零 Kotlin 改动**。
library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../../core/log.dart';
import '../../domain/ports/vv_file_source.dart';
import 'channel.dart';

class PlatformVvFileSource implements VvFileSource {
  const PlatformVvFileSource();

  /// 日志 tag：复用 deep link 的，便于把「选文件」与「解析」串成一条线。
  static const String _tag = LogTags.router;

  @override
  Future<String> readAsString(Uri uri) async {
    final path = uri.scheme == 'content'
        ? await resolveContentUri(uri)
        : _filePath(uri);
    if (path == null || path.isEmpty) {
      // 不把 uri 拼进异常：可能含用户名等隐私（R04）。
      throw const VvSourceUnavailableException('unresolvable_uri');
    }

    final file = File(path);
    final int length;
    try {
      length = await file.length();
    } on FileSystemException {
      throw const VvSourceUnavailableException('not_found');
    }
    // 先看大小再读：外部投递的超大文件不该先进内存再判（`maxBytes`）。
    if (length > VvFileSource.maxBytes) {
      throw const VvSourceUnavailableException('too_large');
    }

    try {
      // Android 的 content URI 经 resolver 拿到的是真实路径，按文件读即可。
      final bytes = await file.readAsBytes();
      return utf8.decode(bytes);
    } on FileSystemException {
      throw const VvSourceUnavailableException('permission_denied');
    } on FormatException {
      // 非 UTF-8：`.vv` 是纯文本，解不出来就是文件不对。
      throw const VvSourceUnavailableException('read_failed');
    }
  }

  @override
  Future<String?> resolveContentUri(Uri uri) async {
    if (uri.scheme != 'content') return _filePath(uri);
    try {
      final path = await SpiceChannel.resolveContentUri(uri.toString());
      if (path == null || path.isEmpty) return null;
      return path;
    } on PlatformException catch (e) {
      // message 可能由原生侧拼过参数，Log.warn 内部会过 LogRedactor。
      Log.warn(_tag, 'vv: resolveContentUri failed (${e.code})');
      return null;
    }
  }

  @override
  Future<Uri?> pickVvFile() async {
    final FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['vv'],
        // 不要 withData：`.vv` 只有几 KB，但 withData 会把整份内容搬进内存，
        // 且我们随后还要按 path 读一遍——两次读同一份数据没有意义。
        withData: false,
      );
    } catch (e) {
      // 平台选择器不可用（无 GUI、权限被拒、用户中断）不该让首页崩掉。
      Log.warn(_tag, 'vv: file picker unavailable');
      throw const VvSourceUnavailableException('unresolvable_uri');
    }
    // 取消选择是**正常路径**：返回 null，调用方静默返回，不弹错。
    final file = picked?.files.singleOrNull;
    if (file == null) return null;
    final path = file.path;
    if (path == null || path.isEmpty) return null;
    return Uri.file(path);
  }

  /// `file://` 或裸路径 → 文件路径；其他 scheme 返回 null。
  String? _filePath(Uri uri) {
    if (uri.scheme == 'file') return uri.toFilePath();
    // 裸路径：`Uri.parse('/sdcard/a.vv')` 的 scheme 为空、path 即路径。
    if (uri.scheme.isEmpty && uri.path.isNotEmpty) return uri.path;
    return null;
  }
}