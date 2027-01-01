import '../data/session/channel.dart';

/// 监听文件打开事件
///
/// **PR2 说明**：通道常量已收敛到 `data/session/channel.dart`（G7/L4）。
class FileOpenedObserver {
  static void Function(String uri)? onFileOpened;

  static void initialize() {
    SpiceChannel.setCallHandler((call) async {
      if (call.method == 'onFileOpened') {
        final args = call.arguments;
        final uri = args is Map ? args['uri'] as String? : null;
        if (uri != null && onFileOpened != null) {
          onFileOpened!(uri);
        }
      }
      return null;
    });
  }
}
