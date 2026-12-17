import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 系统文件选择器（SAF，`ACTION_OPEN_DOCUMENT`）。
///
/// 与 `file_picker` 的区别：直接返回 `content://` URI 并申请持久化读权限，
/// **不会把几 GB 的视频先复制到应用缓存目录**。media_kit / libmpv 可直接播放
/// `content://`，播放入口统一使用本服务；桌面端仍走 `file_picker` 原生对话框。
class DevicePicker {
  const DevicePicker._();

  static const MethodChannel _channel = MethodChannel('stormplayer/files');

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// 弹出系统文件选择器，返回所选文件的 URI 列表；取消或失败返回空列表。
  static Future<List<String>> pickFiles({bool multiple = true}) async {
    if (!isSupported) return const <String>[];
    try {
      final result = await _channel.invokeMethod<List<dynamic>>(
        'pickFiles',
        <String, dynamic>{'multiple': multiple},
      );
      if (result == null) return const <String>[];
      return result.whereType<String>().where((s) => s.isNotEmpty).toList();
    } on PlatformException {
      return const <String>[];
    } on MissingPluginException {
      return const <String>[];
    }
  }
}