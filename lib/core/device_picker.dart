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

  static const MethodChannel _channel = MethodChannel('lstormplayer/files');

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

  /// 解析 `content://` URI 对应的真实文件名（通过 ContentResolver 查询
  /// `OpenableColumns.DISPLAY_NAME`）。返回值与 [uris] 一一对应，失败的位置为空串。
  ///
  /// 例如 `content://media/external/video/media/1000038173` 本身只有数字 id，
  /// 必须查询后才能得到 `lstormplayer_test.mp4` 这样的可读标题。
  static Future<List<String>> displayNames(List<String> uris) async {
    if (!isSupported || uris.isEmpty) return const <String>[];
    try {
      final result = await _channel.invokeMethod<List<dynamic>>(
        'displayNames',
        <String, dynamic>{'uris': uris},
      );
      if (result == null) return const <String>[];
      return result.map((e) => e is String ? e : '').toList();
    } on PlatformException {
      return const <String>[];
    } on MissingPluginException {
      return const <String>[];
    }
  }

  /// 把 PNG 截图保存到系统相册（Android 10+ 通过 MediaStore，无需存储权限）。
  ///
  /// 成功返回相对路径（如 `Pictures/LstormPlayer/xxx.png`），失败或不支持返回 null。
  static Future<String?> saveImageToGallery(
    Uint8List bytes, {
    required String name,
  }) async {
    if (!isSupported || bytes.isEmpty) return null;
    try {
      final result = await _channel.invokeMethod<String>(
        'saveImage',
        <String, dynamic>{
          'bytes': bytes,
          'name': name,
          'mime': 'image/png',
        },
      );
      return (result == null || result.isEmpty) ? null : result;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 申请读取媒体文件的运行时权限（Android 13+：READ_MEDIA_VIDEO/AUDIO；
  /// 旧版本：READ_EXTERNAL_STORAGE）。已授权时立即返回 true。
  ///
  /// 仅用于重新打开「系统打开方式」传入的 MediaStore `content://` URI；
  /// 通过 SAF 选择的文件自带持久化读权限，不依赖该权限。
  static Future<bool> ensureMediaPermissions() async {
    if (!isSupported) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('requestMediaPermissions');
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return true;
    }
  }
}
