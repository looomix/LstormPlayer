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
  static Stream<String> get opened => _opened.stream;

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

  /// 从命令行参数里挑选可直接打开的媒体 / 字幕路径（跳过以 `-` 开头的参数）。
  static List<String> mediaArgs(List<String> args) =>
      args.where((a) => a.isNotEmpty && !a.startsWith('-')).toList();
}