import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 画中画（Picture-in-Picture）桥接。
///
/// 原生侧实现见 `android/app/src/main/kotlin/.../MainActivity.kt`：
/// - `enterPip`：主动进入画中画（Android 8.0+）
/// - `setAutoPip`：播放时允许按 Home 键自动进入画中画
class PipService {
  const PipService._();

  static const MethodChannel _channel = MethodChannel('lstormplayer/pip');

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  static Future<bool> enterPip() async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('enterPip');
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> setAutoPip(bool enabled) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setAutoPip', enabled);
    } on PlatformException {
      // 忽略：旧系统不支持画中画。
    } on MissingPluginException {
      // 忽略。
    }
  }
}