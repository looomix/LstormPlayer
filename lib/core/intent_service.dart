import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 系统「打开方式 / 文件关联」桥接。
///
/// - Android：原生侧在 `onCreate` / `onNewIntent` 中把 `ACTION_VIEW` 的 URI
///   通过 `lstormplayer/intent` 通道发回 Dart（`getInitialUri` / `onOpened`）。
/// - 桌面端：使用命令行参数（`main(List<String> args)`）直接传入文件路径。
class IntentService {
  const IntentService._();

  static const MethodChannel _channel = MethodChannel('lstormplayer/intent');
  static final StreamController<String> _opened =
      StreamController<String>.broadcast();
  static bool _listening = false;

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// 外部通过系统打开的文件 URI 流（应用运行期间）。
  static Stream<String> get opened {
    _ensureListening();
    return _opened.stream;
  }

  /// 启动应用时携带的 URI（仅 Android，消费一次）。
  static Future<String?> takeInitialUri() async {
    if (!isSupported) return null;
    _ensureListening();
    try {
      return await _channel.invokeMethod<String>('getInitialUri');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static void _ensureListening() {
    if (_listening || !isSupported) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'opened') {
        final uri = call.arguments as String?;
        if (uri != null && uri.isNotEmpty && !_opened.isClosed) {
          _opened.add(uri);
        }
      }
      return null;
    });
  }

  /// 从命令行参数里挑选可直接打开的文件路径（跳过以 `-` 开头的参数）。
  static List<String> mediaArgs(List<String> args) =>
      args.where((a) => a.isNotEmpty && !a.startsWith('-')).toList();

  /// M3U 播放列表允许读取的最大字节数，避免误选超大文件占满内存。
  static const int maxPlaylistBytes = 8 * 1024 * 1024;

  /// 把本地路径 / file:// URI / Android content:// URI 读取为字节。
  ///
  /// 读取失败或超过 [maxPlaylistBytes] 返回 null，由调用方提示用户。
  static Future<Uint8List?> readUriBytes(String target) async {
    if (target.isEmpty) return null;
    if (isSupported) {
      try {
        return await _channel.invokeMethod<Uint8List>(
          'readBytes',
          <String, dynamic>{'uri': target},
        );
      } on PlatformException {
        return null;
      } on MissingPluginException {
        return null;
      }
    }
    final local = localPathOf(target);
    if (local == null) return null;
    try {
      final file = File(local);
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length > maxPlaylistBytes) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// 把本地路径或 file:// URI 还原为文件系统路径；content:// 等虚拟 URI 返回 null。
  static String? localPathOf(String target) {
    if (target.isEmpty || target.startsWith('content://')) return null;
    if (target.startsWith('file://')) {
      try {
        return Uri.parse(target).toFilePath();
      } catch (_) {
        return null;
      }
    }
    // 其他 scheme://（非 Windows 盘符路径）不是本地文件。
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(target)) return null;
    return target;
  }
}
