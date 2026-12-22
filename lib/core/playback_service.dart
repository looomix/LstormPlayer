import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'models.dart';

/// 系统级播放辅助：
/// - 音频焦点（audio_session）：来电或其他 App 播放时自动暂停，焦点回来时恢复；
/// - 屏幕常亮（wakelock_plus）：播放中保持亮屏，暂停/退出时释放。
///
/// 所有调用都带平台判断与异常兜底，桌面端不支持的能力会静默跳过。
class PlaybackService {
  const PlaybackService._();

  static bool _sessionConfigured = false;
  static bool _interrupted = false;
  static Future<void> Function(bool resume)? _onInterruption;
  static Future<void> Function()? _onBecomingNoisy;
  static bool _screenOn = false;

  /// 配置音频会话并监听焦点变化。
  ///
  /// [onInterruption] 参数语义：`false` = 音频焦点被抢占（应暂停），
  /// `true` = 焦点归还（若被抢占前正在播放则可恢复，由控制器判断）。
  static Future<void> init({
    required Future<void> Function(bool resume) onInterruption,
    Future<void> Function()? onBecomingNoisy,
  }) async {
    _onInterruption = onInterruption;
    _onBecomingNoisy = onBecomingNoisy;
    if (kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS && !Platform.isMacOS) return;
    if (_sessionConfigured) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      session.interruptionEventStream.listen((event) {
        final cb = _onInterruption;
        if (cb == null) return;
        if (event.begin) {
          _interrupted = true;
          if (event.type == AudioInterruptionType.duck) return;
          cb(false);
        } else {
          if (!_interrupted) return;
          _interrupted = false;
          // duck 结束只是恢复原音量，不需要也不应该触发播放。
          if (event.type == AudioInterruptionType.duck) return;
          cb(true);
        }
      });
      session.becomingNoisyEventStream.listen((_) {
        // 拔出耳机 / 蓝牙断开：立即暂停，且不设置焦点归还恢复标记。
        _interrupted = false;
        final noisy = _onBecomingNoisy;
        if (noisy != null) {
          noisy();
        } else {
          _onInterruption?.call(false);
        }
      });
      _sessionConfigured = true;
    } catch (_) {
      // 平台不支持或插件未注册时忽略。
    }
  }

  /// 按需开启/关闭屏幕常亮。
  static Future<void> setScreenOn(bool on) async {
    if (on == _screenOn) return;
    if (kIsWeb) return;
    try {
      await WakelockPlus.toggle(enable: on);
      _screenOn = on;
    } catch (_) {
      // 不支持时忽略，保持原状态以便下次重试。
    }
  }

  static bool get screenOn => _screenOn;
}

/// 把当前设置转换成可读的诊断文本（用于「导出诊断信息」）。
String buildDiagnostics({
  required AppSettings settings,
  required String appVersion,
  required String engine,
  required int mediaCount,
  required int resumeCount,
  required int favoriteCount,
  required int libraryFolderCount,
  required int bookmarkCount,
  String? currentMedia,
  String? currentError,
}) {
  final now = DateTime.now().toIso8601String();
  final sb = StringBuffer()
    ..writeln('LstormPlayer 诊断信息')
    ..writeln('生成时间: $now')
    ..writeln('版本: $appVersion')
    ..writeln('系统: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}')
    ..writeln('引擎: $engine')
    ..writeln('平台: ${Platform.isAndroid ? 'Android' : (Platform.isWindows ? 'Windows' : (Platform.isMacOS ? 'macOS' : (Platform.isLinux ? 'Linux' : '其他')))}')
    ..writeln()
    ..writeln('[播放状态]')
    ..writeln('当前媒体: ${currentMedia == null || currentMedia.isEmpty ? '(无)' : currentMedia}')
    ..writeln('最近错误: ${currentError ?? '(无)'}')
    ..writeln('播放列表条数: $mediaCount')
    ..writeln('续播记录: $resumeCount · 收藏: $favoriteCount · 媒体库文件夹: $libraryFolderCount · 书签: $bookmarkCount')
    ..writeln()
    ..writeln('[关键设置]')
    ..writeln('硬件解码: ${settings.hardwareDecode}')
    ..writeln('画面比例: ${settings.aspectMode} · 色调映射: ${settings.toneMapping} · 着色器: ${settings.shaderPreset}')
    ..writeln('均衡器: ${settings.eqPreset} · 响度归一化: ${settings.loudNorm} · 下混立体声: ${settings.downmixStereo}')
    ..writeln('音画延迟: 音频 ${settings.audioDelayMs.round()}ms · 字幕 ${settings.subtitleDelayMs.round()}ms')
    ..writeln('字幕编码: ${settings.subtitleEncoding} · 字号: ${settings.subtitleFontSize.round()} · 双语字幕: ${settings.secondarySubtitle}')
    ..writeln('倍速: ${settings.rate} · 音调修正: ${settings.pitchCorrection}')
    ..writeln('错误自动跳过: ${settings.autoSkipOnError} · 播放常亮: ${settings.keepScreenOn}')
    ..writeln()
    ..writeln('[说明] 诊断信息仅包含本机配置与统计，不含任何账号、网络或个人信息。');
  return sb.toString();
}