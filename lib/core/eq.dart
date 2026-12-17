/// 音频滤镜构造：均衡器、响度归一化、声道下混（纯函数，输出 mpv `af` / 属性值）。
library;

import 'models.dart';

const List<int> kEqFrequencies = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];

/// 生成 ffmpeg 风格 `equalizer` 滤镜链；全为 0 时返回空串。
String buildEqualizerFilter(List<double> gains) {
  if (gains.isEmpty) return '';
  final parts = <String>[];
  for (var i = 0; i < gains.length && i < kEqFrequencies.length; i++) {
    final g = gains[i];
    if (g.abs() < 0.05) continue;
    parts.add('equalizer=f=${kEqFrequencies[i]}:t=q:w=1:g=${g.toStringAsFixed(1)}');
  }
  return parts.join(',');
}

/// 组合 mpv `af` 属性值（空滤镜用 `lavfi=[]` 清空）。
String buildAudioFilter({
  required String eqPresetId,
  required bool loudNorm,
  List<AudioEqPreset> presets = kEqPresets,
}) {
  final filters = <String>[];
  if (eqPresetId != 'off') {
    AudioEqPreset? preset;
    for (final p in presets) {
      if (p.id == eqPresetId) {
        preset = p;
        break;
      }
    }
    if (preset != null) {
      final eq = buildEqualizerFilter(preset.gains);
      if (eq.isNotEmpty) filters.add(eq);
    }
  }
  if (loudNorm) {
    filters.add('loudnorm=I=-16:TP=-1.5:LRA=11');
  }
  if (filters.isEmpty) return 'lavfi=[]';
  // 多个滤镜用 lavfi 图串联，保证被 mpv 作为单个滤镜层接受。
  return 'lavfi=[${filters.join(',')}]';
}

/// mpv `audio-delay` 属性值（秒，保留 3 位小数）。
String formatAudioDelay(double ms) => (ms / 1000).toStringAsFixed(3);

/// mpv `audio-channels` 属性值。
String audioChannelsValue(bool downmixStereo) => downmixStereo ? 'stereo' : 'auto-safe';