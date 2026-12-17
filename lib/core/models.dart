/// 应用数据模型：续播记录、偏好设置、画质预设。
///
/// 所有模型都只使用基础类型并手写 `toJson` / `fromJson`，
/// 这样持久化格式稳定、可读，也便于单元测试。
library;

/// 单条续播记录（按媒体路径索引）。
class ResumeEntry {
  const ResumeEntry({
    required this.positionMs,
    required this.durationMs,
    required this.updatedAt,
  });

  final int positionMs;
  final int durationMs;
  final int updatedAt;

  factory ResumeEntry.fromJson(Map<String, dynamic> json) => ResumeEntry(
        positionMs: (json['p'] as num?)?.toInt() ?? 0,
        durationMs: (json['d'] as num?)?.toInt() ?? 0,
        updatedAt: (json['t'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'p': positionMs,
        'd': durationMs,
        't': updatedAt,
      };
}

/// 画质预设（对应暴风影音「左眼键 / 画质增强」的思路，由 mpv 色彩参数实现）。
class VideoPreset {
  const VideoPreset({
    required this.id,
    required this.label,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.gamma,
    required this.sharpen,
  });

  final String id;
  final String label;
  final double brightness; // -100..100
  final double contrast; // -100..100
  final double saturation; // -100..100
  final double gamma; // -100..100
  final double sharpen; // 0..1
}

const List<VideoPreset> kVideoPresets = [
  VideoPreset(
    id: 'standard',
    label: '标准',
    brightness: 0,
    contrast: 0,
    saturation: 0,
    gamma: 0,
    sharpen: 0,
  ),
  VideoPreset(
    id: 'vivid',
    label: '鲜艳',
    brightness: 2,
    contrast: 8,
    saturation: 18,
    gamma: 0,
    sharpen: 0.25,
  ),
  VideoPreset(
    id: 'cinema',
    label: '影院',
    brightness: -2,
    contrast: 6,
    saturation: -4,
    gamma: 4,
    sharpen: 0,
  ),
  VideoPreset(
    id: 'sharp',
    label: '锐利',
    brightness: 0,
    contrast: 4,
    saturation: 4,
    gamma: 0,
    sharpen: 0.5,
  ),
];

/// 皮肤标识（与 theme.dart 中的皮肤定义一一对应）。
const String kSkinClassicBlue = 'classicBlue';
const String kSkinMidnight = 'midnight';
const String kSkinAnniversary = 'anniversary';
const List<String> kSkinIds = [
  kSkinClassicBlue,
  kSkinMidnight,
  kSkinAnniversary,
];

/// 应用偏好设置。
class AppSettings {
  const AppSettings({
    this.resumePlayback = true,
    this.autoSubtitle = true,
    this.skinId = kSkinClassicBlue,
    this.subtitleFontSize = 22,
    this.subtitleBottom = 96,
    this.subtitleDelayMs = 0,
    this.brightness = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.gamma = 0,
    this.sharpen = 0,
    this.deinterlace = false,
    this.volume = 100,
    this.rate = 1.0,
    this.playlistMode = 'none',
  });

  final bool resumePlayback;
  final bool autoSubtitle;
  final String skinId;
  final double subtitleFontSize;
  final double subtitleBottom;
  final double subtitleDelayMs;
  final double brightness;
  final double contrast;
  final double saturation;
  final double gamma;
  final double sharpen;
  final bool deinterlace;
  final double volume;
  final double rate;
  final String playlistMode;

  AppSettings copyWith({
    bool? resumePlayback,
    bool? autoSubtitle,
    String? skinId,
    double? subtitleFontSize,
    double? subtitleBottom,
    double? subtitleDelayMs,
    double? brightness,
    double? contrast,
    double? saturation,
    double? gamma,
    double? sharpen,
    bool? deinterlace,
    double? volume,
    double? rate,
    String? playlistMode,
  }) {
    return AppSettings(
      resumePlayback: resumePlayback ?? this.resumePlayback,
      autoSubtitle: autoSubtitle ?? this.autoSubtitle,
      skinId: skinId ?? this.skinId,
      subtitleFontSize: subtitleFontSize ?? this.subtitleFontSize,
      subtitleBottom: subtitleBottom ?? this.subtitleBottom,
      subtitleDelayMs: subtitleDelayMs ?? this.subtitleDelayMs,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      gamma: gamma ?? this.gamma,
      sharpen: sharpen ?? this.sharpen,
      deinterlace: deinterlace ?? this.deinterlace,
      volume: volume ?? this.volume,
      rate: rate ?? this.rate,
      playlistMode: playlistMode ?? this.playlistMode,
    );
  }

  /// 当前画质参数是否与某个预设完全一致，返回预设 id；否则返回 `custom`。
  String get presetId {
    for (final p in kVideoPresets) {
      if ((p.brightness - brightness).abs() < 0.01 &&
          (p.contrast - contrast).abs() < 0.01 &&
          (p.saturation - saturation).abs() < 0.01 &&
          (p.gamma - gamma).abs() < 0.01 &&
          (p.sharpen - sharpen).abs() < 0.01) {
        return p.id;
      }
    }
    return 'custom';
  }

  /// 是否有任何非默认的画质增强参数。
  bool get hasVideoEnhancement =>
      brightness != 0 ||
      contrast != 0 ||
      saturation != 0 ||
      gamma != 0 ||
      sharpen != 0 ||
      deinterlace;

  AppSettings applyPreset(VideoPreset p) => copyWith(
        brightness: p.brightness,
        contrast: p.contrast,
        saturation: p.saturation,
        gamma: p.gamma,
        sharpen: p.sharpen,
      );

  static double _d(Object? v, double fallback) =>
      v is num ? v.toDouble() : fallback;

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        resumePlayback: json['resumePlayback'] as bool? ?? true,
        autoSubtitle: json['autoSubtitle'] as bool? ?? true,
        skinId: kSkinIds.contains(json['skinId'])
            ? json['skinId'] as String
            : kSkinClassicBlue,
        subtitleFontSize:
            _d(json['subtitleFontSize'], 22).clamp(12, 48).toDouble(),
        subtitleBottom: _d(json['subtitleBottom'], 96).clamp(0, 300).toDouble(),
        subtitleDelayMs:
            _d(json['subtitleDelayMs'], 0).clamp(-30000, 30000).toDouble(),
        brightness: _d(json['brightness'], 0).clamp(-100, 100).toDouble(),
        contrast: _d(json['contrast'], 0).clamp(-100, 100).toDouble(),
        saturation: _d(json['saturation'], 0).clamp(-100, 100).toDouble(),
        gamma: _d(json['gamma'], 0).clamp(-100, 100).toDouble(),
        sharpen: _d(json['sharpen'], 0).clamp(0, 1).toDouble(),
        deinterlace: json['deinterlace'] as bool? ?? false,
        volume: _d(json['volume'], 100).clamp(0, 100).toDouble(),
        rate: _d(json['rate'], 1.0).clamp(0.25, 4.0).toDouble(),
        playlistMode: const {'none', 'loop', 'single'}
                .contains(json['playlistMode'])
            ? json['playlistMode'] as String
            : 'none',
      );

  Map<String, dynamic> toJson() => {
        'resumePlayback': resumePlayback,
        'autoSubtitle': autoSubtitle,
        'skinId': skinId,
        'subtitleFontSize': subtitleFontSize,
        'subtitleBottom': subtitleBottom,
        'subtitleDelayMs': subtitleDelayMs,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'gamma': gamma,
        'sharpen': sharpen,
        'deinterlace': deinterlace,
        'volume': volume,
        'rate': rate,
        'playlistMode': playlistMode,
      };
}