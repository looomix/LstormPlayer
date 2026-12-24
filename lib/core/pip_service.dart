import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 画中画（Picture-in-Picture）桥接。
///
/// 原生侧实现见 `android/app/src/main/kotlin/.../MainActivity.kt`：
/// - `enterPip`：主动进入画中画（Android 8.0+），可携带按当前视频计算的宽高比
/// - `setAutoPip`：播放时允许按 Home 键自动进入画中画，并同步宽高比
class PipService {
  const PipService._();

  static const MethodChannel _channel = MethodChannel('lstormplayer/pip');

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// 按视频宽高比进入画中画；[aspectRatio] 为 宽/高，为空时退化为 16:9。
  static Future<bool> enterPip({double? aspectRatio}) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('enterPip', <String, dynamic>{
        'aspect': _safeAspect(aspectRatio),
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 开关自动进入画中画，并同步当前视频宽高比。
  static Future<void> setAutoPip(bool enabled, {double? aspectRatio}) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setAutoPip', <String, dynamic>{
        'enabled': enabled,
        'aspect': _safeAspect(aspectRatio),
      });
    } on PlatformException {
      // 忽略：旧系统不支持画中画。
    } on MissingPluginException {
      // 忽略。
    }
  }

  /// 把宽高比限制在系统画中画允许的 1:2.39 ~ 2.39:1 区间。
  static double _safeAspect(double? aspectRatio) {
    final raw = aspectRatio;
    if (raw == null || raw.isNaN || raw.isInfinite || raw <= 0) {
      return 16 / 9;
    }
    const minAspect = 1 / 2.39;
    const maxAspect = 2.39;
    return raw.clamp(minAspect, maxAspect).toDouble();
  }
}