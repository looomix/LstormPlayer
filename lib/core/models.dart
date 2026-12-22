/// 应用数据模型：续播记录、偏好设置、画质/音频预设、书签、统计、窗口状态。
///
/// 所有模型都只使用基础类型并手写 `toJson` / `fromJson`，
/// 这样持久化格式稳定、可读，也便于单元测试。
library;

int _intOf(Object? v) {
  if (v is int) return v;
  if (v is num && v.isFinite) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? 0;
  return 0;
}

double _doubleOf(Object? v, double fallback) {
  if (v is num && v.isFinite) return v.toDouble();
  if (v is String) return double.tryParse(v.trim()) ?? fallback;
  return fallback;
}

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
        positionMs: _intOf(json['p']),
        durationMs: _intOf(json['d']),
        updatedAt: _intOf(json['t']),
      );

  Map<String, dynamic> toJson() => {
        'p': positionMs,
        'd': durationMs,
        't': updatedAt,
      };
}

/// 书签：记录媒体中某个值得回看的时间点。
class Bookmark {
  const Bookmark({
    required this.positionMs,
    this.note = '',
    required this.createdAt,
  });

  final int positionMs;
  final String note;
  final int createdAt;

  factory Bookmark.fromJson(Map<String, dynamic> json) => Bookmark(
        positionMs: _intOf(json['p']),
        note: json['n'] is String ? json['n'] as String : '',
        createdAt: _intOf(json['t']),
      );

  Map<String, dynamic> toJson() => {
        'p': positionMs,
        'n': note,
        't': createdAt,
      };
}

/// 单个媒体的播放统计。
class PlayStat {
  const PlayStat({
    this.playCount = 0,
    this.watchedMs = 0,
    this.lastPlayedAt = 0,
  });

  final int playCount;
  final int watchedMs;
  final int lastPlayedAt;

  PlayStat copyWith({int? playCount, int? watchedMs, int? lastPlayedAt}) =>
      PlayStat(
        playCount: playCount ?? this.playCount,
        watchedMs: watchedMs ?? this.watchedMs,
        lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      );

  factory PlayStat.fromJson(Map<String, dynamic> json) => PlayStat(
        playCount: _intOf(json['c']),
        watchedMs: _intOf(json['w']),
        lastPlayedAt: _intOf(json['t']),
      );

  Map<String, dynamic> toJson() => {
        'c': playCount,
        'w': watchedMs,
        't': lastPlayedAt,
      };
}

/// 按文件记忆的音轨 / 字幕轨道选择。
class TrackMemory {
  const TrackMemory({this.audioId, this.subtitleId});

  final String? audioId;
  final String? subtitleId;

  factory TrackMemory.fromJson(Map<String, dynamic> json) => TrackMemory(
        audioId: json['a'] is String ? json['a'] as String : null,
        subtitleId: json['s'] is String ? json['s'] as String : null,
      );

  Map<String, dynamic> toJson() => {
        if (audioId != null) 'a': audioId,
        if (subtitleId != null) 's': subtitleId,
      };
}

/// 桌面窗口位置/尺寸持久化数据。
class WindowBounds {
  const WindowBounds({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.maximized = false,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final bool maximized;

  factory WindowBounds.fromJson(Map<String, dynamic> json) => WindowBounds(
        x: _doubleOf(json['x'], 0),
        y: _doubleOf(json['y'], 0),
        width: _doubleOf(json['w'], 1240),
        height: _doubleOf(json['h'], 780),
        maximized: json['m'] is bool ? json['m'] as bool : false,
      );

  Map<String, dynamic> toJson() => {
        'x': x,
        'y': y,
        'w': width,
        'h': height,
        'm': maximized,
      };
}

/// 画质预设：由 mpv 色彩参数实现的常用画面风格。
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

/// 均衡器预设（10 段，单位 dB，频率依次为 31/62/125/250/500/1k/2k/4k/8k/16k Hz）。
class AudioEqPreset {
  const AudioEqPreset(
      {required this.id, required this.label, required this.gains});

  final String id;
  final String label;
  final List<double> gains;

  bool get isFlat => gains.every((g) => g.abs() < 0.01);
}

const List<AudioEqPreset> kEqPresets = [
  AudioEqPreset(id: 'off', label: '关闭', gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  AudioEqPreset(
    id: 'bass',
    label: '重低音',
    gains: [6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
  ),
  AudioEqPreset(
    id: 'pop',
    label: '流行',
    gains: [-1, 1, 3, 4, 2, 0, -1, -1, 1, 2],
  ),
  AudioEqPreset(
    id: 'rock',
    label: '摇滚',
    gains: [4, 3, 1, -1, -2, -1, 2, 3, 4, 4],
  ),
  AudioEqPreset(
    id: 'vocal',
    label: '人声',
    gains: [-2, -1, 0, 1, 3, 5, 4, 2, 0, -1],
  ),
  AudioEqPreset(
    id: 'classic',
    label: '古典',
    gains: [4, 3, 2, 1, -1, -1, 0, 2, 3, 4],
  ),
];

/// 画面比例模式。
class AspectMode {
  const AspectMode({required this.id, required this.label});

  final String id;
  final String label;
}

const List<AspectMode> kAspectModes = [
  AspectMode(id: 'auto', label: '适应画面'),
  AspectMode(id: '16:9', label: '16:9'),
  AspectMode(id: '4:3', label: '4:3'),
  AspectMode(id: 'fill', label: '拉伸填充'),
];

/// 着色器预设（内置 GLSL，写入应用目录后交给 libmpv 的 glsl-shaders）。
class ShaderPreset {
  const ShaderPreset({
    required this.id,
    required this.label,
    required this.fileName,
    required this.source,
  });

  final String id;
  final String label;
  final String fileName;
  final String source;
}

/// 轻量锐化 + 对比度自适应锐化的 GLSL 片段（mpv 用户着色器语法）。
const String _kCasLikeShader = '''
//!DESC LstormPlayer CAS
//!HOOK MAIN
//!BIND HOOKED
//!SIZE 384 216
//!FLOAT
//!COMPONENTS 3
vec4 hook() {
    vec2 texel = 1.0 / HOOKED_size;
    vec3 c = HOOKED_tex(HOOKED_pos).rgb;
    vec3 n = HOOKED_tex(HOOKED_pos + vec2(0.0, -texel.y)).rgb;
    vec3 s = HOOKED_tex(HOOKED_pos + vec2(0.0, texel.y)).rgb;
    vec3 w = HOOKED_tex(HOOKED_pos + vec2(-texel.x, 0.0)).rgb;
    vec3 e = HOOKED_tex(HOOKED_pos + vec2(texel.x, 0.0)).rgb;
    vec3 blur = (n + s + w + e) * 0.25;
    vec3 sharp = c + (c - blur) * 0.55;
    return vec4(clamp(sharp, 0.0, 1.0), 1.0);
}
''';

const String _kSharpenShader = '''
//!DESC LstormPlayer Sharpen
//!HOOK MAIN
//!BIND HOOKED
//!SIZE 384 216
//!FLOAT
//!COMPONENTS 3
vec4 hook() {
    vec2 texel = 1.0 / HOOKED_size;
    vec3 c = HOOKED_tex(HOOKED_pos).rgb;
    vec3 n = HOOKED_tex(HOOKED_pos + vec2(0.0, -texel.y)).rgb;
    vec3 s = HOOKED_tex(HOOKED_pos + vec2(0.0, texel.y)).rgb;
    vec3 w = HOOKED_tex(HOOKED_pos + vec2(-texel.x, 0.0)).rgb;
    vec3 e = HOOKED_tex(HOOKED_pos + vec2(texel.x, 0.0)).rgb;
    vec3 blur = (n + s + w + e) * 0.25;
    vec3 sharp = mix(c, c * 2.0 - blur, 0.35);
    return vec4(clamp(sharp, 0.0, 1.0), 1.0);
}
''';

const List<ShaderPreset> kShaderPresets = [
  ShaderPreset(id: 'off', label: '关闭', fileName: '', source: ''),
  ShaderPreset(
    id: 'cas',
    label: 'CAS 锐化',
    fileName: 'storm_cas.glsl',
    source: _kCasLikeShader,
  ),
  ShaderPreset(
    id: 'unsharp',
    label: '轻锐化',
    fileName: 'storm_unsharp.glsl',
    source: _kSharpenShader,
  ),
];

/// 皮肤标识（与 theme.dart 中的皮肤定义一一对应）。
const String kSkinClassicBlue = 'classicBlue';
const String kSkinMidnight = 'midnight';
const String kSkinPorcelain = 'porcelain';
const String kSkinAurora = 'aurora';
const String kSkinEmerald = 'emerald';
const String kSkinSunset = 'sunset';
const String kSkinSakura = 'sakura';
const String kSkinOcean = 'ocean';

/// 自定义主题的皮肤 id 前缀（与 theme.dart 的 StormPalette.customPrefix 保持一致）。
const String kCustomSkinPrefix = 'custom:';
const List<String> kSkinIds = [
  kSkinClassicBlue,
  kSkinMidnight,
  kSkinPorcelain,
  kSkinAurora,
  kSkinEmerald,
  kSkinSunset,
  kSkinSakura,
  kSkinOcean,
];

const Set<String> kHardwareDecodeModes = {'auto-safe', 'auto', 'no'};

/// 色调映射下拉选项（id, 中文标签），设置页与播放设置面板共用。
const List<(String, String)> kToneMappingOptions = [
  ('off', '关闭'),
  ('auto', '自动'),
  ('spline', 'Spline'),
  ('bt.2390', 'BT.2390'),
  ('reinhard', 'Reinhard'),
  ('mobius', 'Mobius'),
  ('clip', 'Clip'),
];
const Set<String> kToneMappingModes = {
  'off',
  'auto',
  'spline',
  'bt.2390',
  'reinhard',
  'mobius',
  'clip',
};
const Set<String> kSubtitleEncodings = {
  'auto',
  'utf-8',
  'gb18030',
  'big5',
  'shift_jis',
};

/// 字幕编码下拉选项（id, 中文标签），设置页与播放设置面板共用。
const List<(String, String)> kSubtitleEncodingOptions = [
  ('auto', '自动探测'),
  ('utf-8', 'UTF-8'),
  ('gb18030', 'GBK / GB18030'),
  ('big5', 'Big5'),
  ('shift_jis', 'Shift_JIS'),
];

/// 界面支持的显示语言：简体中文、繁體中文、英语、韩语、日语、俄语、德语、法语、西班牙语、阿拉伯语。
const List<String> kLanguageList = [
  'zh',
  'zh-Hant',
  'en',
  'ko',
  'ja',
  'ru',
  'de',
  'fr',
  'es',
  'ar',
];
const Set<String> kLanguages = {
  'zh',
  'zh-Hant',
  'en',
  'ko',
  'ja',
  'ru',
  'de',
  'fr',
  'es',
  'ar',
};

/// 应用偏好设置。
class AppSettings {
  const AppSettings({
    this.resumePlayback = true,
    this.autoSubtitle = true,
    this.skinId = kSkinClassicBlue,
    this.customSkinJson = '',
    this.language = 'zh',
    this.subtitleFontSize = 22,
    this.subtitleBottom = 96,
    this.subtitleDelayMs = 0,
    this.subtitleEncoding = 'auto',
    this.subtitleBold = true,
    this.subtitleColor = 'FFFFFF',
    this.subtitleBorder = 3,
    this.subtitleFontFamily = '',
    this.keepAssStyle = false,
    this.secondarySubtitle = false,
    this.brightness = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.gamma = 0,
    this.hue = 0,
    this.sharpen = 0,
    this.deinterlace = false,
    this.toneMapping = 'off',
    this.shaderPreset = 'off',
    this.frameSync = false,
    this.aspectMode = 'auto',
    this.volume = 100,
    this.rate = 1.0,
    this.pitchCorrection = true,
    this.playlistMode = 'none',
    this.shuffle = false,
    this.audioDelayMs = 0,
    this.eqPreset = 'off',
    this.loudNorm = false,
    this.downmixStereo = false,
    this.hardwareDecode = 'auto-safe',
    this.autoSkipOnError = true,
    this.keepScreenOn = true,
    this.preferredAudioLang = 'zh',
    this.preferredSubtitleLang = 'zh',
  });

  final bool resumePlayback;
  final bool autoSubtitle;
  final String skinId;
  final String customSkinJson;
  final String language;
  final double subtitleFontSize;
  final double subtitleBottom;
  final double subtitleDelayMs;
  final String subtitleEncoding;
  final bool subtitleBold;
  final String subtitleColor;
  final double subtitleBorder;
  final String subtitleFontFamily;
  final bool keepAssStyle;
  final bool secondarySubtitle;
  final double brightness;
  final double contrast;
  final double saturation;
  final double gamma;
  final double hue;
  final double sharpen;
  final bool deinterlace;
  final String toneMapping;
  final String shaderPreset;
  final bool frameSync;
  final String aspectMode;
  final double volume;
  final double rate;
  final bool pitchCorrection;
  final String playlistMode;
  final bool shuffle;
  final double audioDelayMs;
  final String eqPreset;
  final bool loudNorm;
  final bool downmixStereo;
  final String hardwareDecode;
  final bool autoSkipOnError;
  final bool keepScreenOn;
  final String preferredAudioLang;
  final String preferredSubtitleLang;

  AppSettings copyWith({
    bool? resumePlayback,
    bool? autoSubtitle,
    String? skinId,
    String? customSkinJson,
    String? language,
    double? subtitleFontSize,
    double? subtitleBottom,
    double? subtitleDelayMs,
    String? subtitleEncoding,
    bool? subtitleBold,
    String? subtitleColor,
    double? subtitleBorder,
    String? subtitleFontFamily,
    bool? keepAssStyle,
    bool? secondarySubtitle,
    double? brightness,
    double? contrast,
    double? saturation,
    double? gamma,
    double? hue,
    double? sharpen,
    bool? deinterlace,
    String? toneMapping,
    String? shaderPreset,
    bool? frameSync,
    String? aspectMode,
    double? volume,
    double? rate,
    bool? pitchCorrection,
    String? playlistMode,
    bool? shuffle,
    double? audioDelayMs,
    String? eqPreset,
    bool? loudNorm,
    bool? downmixStereo,
    String? hardwareDecode,
    bool? autoSkipOnError,
    bool? keepScreenOn,
    String? preferredAudioLang,
    String? preferredSubtitleLang,
  }) {
    return AppSettings(
      resumePlayback: resumePlayback ?? this.resumePlayback,
      autoSubtitle: autoSubtitle ?? this.autoSubtitle,
      skinId: skinId ?? this.skinId,
      customSkinJson: customSkinJson ?? this.customSkinJson,
      language: language ?? this.language,
      subtitleFontSize: subtitleFontSize ?? this.subtitleFontSize,
      subtitleBottom: subtitleBottom ?? this.subtitleBottom,
      subtitleDelayMs: subtitleDelayMs ?? this.subtitleDelayMs,
      subtitleEncoding: subtitleEncoding ?? this.subtitleEncoding,
      subtitleBold: subtitleBold ?? this.subtitleBold,
      subtitleColor: subtitleColor ?? this.subtitleColor,
      subtitleBorder: subtitleBorder ?? this.subtitleBorder,
      subtitleFontFamily: subtitleFontFamily ?? this.subtitleFontFamily,
      keepAssStyle: keepAssStyle ?? this.keepAssStyle,
      secondarySubtitle: secondarySubtitle ?? this.secondarySubtitle,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      gamma: gamma ?? this.gamma,
      hue: hue ?? this.hue,
      sharpen: sharpen ?? this.sharpen,
      deinterlace: deinterlace ?? this.deinterlace,
      toneMapping: toneMapping ?? this.toneMapping,
      shaderPreset: shaderPreset ?? this.shaderPreset,
      frameSync: frameSync ?? this.frameSync,
      aspectMode: aspectMode ?? this.aspectMode,
      volume: volume ?? this.volume,
      rate: rate ?? this.rate,
      pitchCorrection: pitchCorrection ?? this.pitchCorrection,
      playlistMode: playlistMode ?? this.playlistMode,
      shuffle: shuffle ?? this.shuffle,
      audioDelayMs: audioDelayMs ?? this.audioDelayMs,
      eqPreset: eqPreset ?? this.eqPreset,
      loudNorm: loudNorm ?? this.loudNorm,
      downmixStereo: downmixStereo ?? this.downmixStereo,
      hardwareDecode: hardwareDecode ?? this.hardwareDecode,
      autoSkipOnError: autoSkipOnError ?? this.autoSkipOnError,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      preferredAudioLang: preferredAudioLang ?? this.preferredAudioLang,
      preferredSubtitleLang:
          preferredSubtitleLang ?? this.preferredSubtitleLang,
    );
  }

  /// 当前画质参数是否与某个预设完全一致，返回预设 id；否则返回 `custom`。
  String get presetId {
    for (final p in kVideoPresets) {
      if ((p.brightness - brightness).abs() < 0.01 &&
          (p.contrast - contrast).abs() < 0.01 &&
          (p.saturation - saturation).abs() < 0.01 &&
          (p.gamma - gamma).abs() < 0.01 &&
          (p.sharpen - sharpen).abs() < 0.01 &&
          hue.abs() < 0.01) {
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
      hue != 0 ||
      sharpen != 0 ||
      deinterlace ||
      toneMapping != 'off' ||
      shaderPreset != 'off' ||
      frameSync ||
      aspectMode != 'auto';

  bool get hasAudioTuning =>
      audioDelayMs != 0 ||
      eqPreset != 'off' ||
      loudNorm ||
      downmixStereo ||
      !pitchCorrection;

  AppSettings applyPreset(VideoPreset p) => copyWith(
        brightness: p.brightness,
        contrast: p.contrast,
        saturation: p.saturation,
        gamma: p.gamma,
        sharpen: p.sharpen,
        hue: 0,
      );

  static double _d(Object? v, double fallback) =>
      v is num ? v.toDouble() : fallback;

  static bool _b(Object? v, bool fallback) => v is bool ? v : fallback;

  static String _s(Object? v, String fallback) => v is String ? v : fallback;

  /// 首选语言代码：缺失或非法时回退 `zh`，限制长度并小写。
  static String _lang(Object? v) {
    if (v is! String) return 'zh';
    final t = v.trim().toLowerCase();
    if (t.isEmpty) return 'zh';
    return t.length > 16 ? t.substring(0, 16) : t;
  }

  static String _enum(Object? v, Set<String> allowed, String fallback) =>
      v is String && allowed.contains(v) ? v : fallback;

  /// 皮肤 id：内置皮肤、旧版 `anniversary` 兼容值，以及导入的自定义皮肤 id。
  static String _skinId(Object? v) {
    if (v is! String) return kSkinClassicBlue;
    if (kSkinIds.contains(v)) return v;
    if (v == 'anniversary') return kSkinPorcelain;
    if (v.startsWith(kCustomSkinPrefix) &&
        v.length > kCustomSkinPrefix.length &&
        v.length <= 64) {
      return v;
    }
    return kSkinClassicBlue;
  }

  static String _color(Object? v, String fallback) {
    if (v is! String || v.length != 6) return fallback;
    return RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(v) ? v.toUpperCase() : fallback;
  }

  /// 字体族字符串：去除首尾空白并限制长度，非法值回退为空（跟随系统默认）。
  static String _fontFamily(Object? v) {
    if (v is! String) return '';
    final trimmed = v.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.length > 64 ? trimmed.substring(0, 64) : trimmed;
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        resumePlayback: _b(json['resumePlayback'], true),
        autoSubtitle: _b(json['autoSubtitle'], true),
        skinId: _skinId(json['skinId']),
        customSkinJson: _s(json['customSkinJson'], ''),
        language: _enum(json['language'], kLanguages, 'zh'),
        subtitleFontSize:
            _d(json['subtitleFontSize'], 22).clamp(12, 48).toDouble(),
        subtitleBottom: _d(json['subtitleBottom'], 96).clamp(0, 300).toDouble(),
        subtitleDelayMs:
            _d(json['subtitleDelayMs'], 0).clamp(-30000, 30000).toDouble(),
        subtitleEncoding:
            _enum(json['subtitleEncoding'], kSubtitleEncodings, 'auto'),
        subtitleBold: _b(json['subtitleBold'], true),
        subtitleColor: _color(json['subtitleColor'], 'FFFFFF'),
        subtitleBorder: _d(json['subtitleBorder'], 3).clamp(0, 8).toDouble(),
        subtitleFontFamily: _fontFamily(json['subtitleFontFamily']),
        keepAssStyle: _b(json['keepAssStyle'], false),
        secondarySubtitle: _b(json['secondarySubtitle'], false),
        brightness: _d(json['brightness'], 0).clamp(-100, 100).toDouble(),
        contrast: _d(json['contrast'], 0).clamp(-100, 100).toDouble(),
        saturation: _d(json['saturation'], 0).clamp(-100, 100).toDouble(),
        gamma: _d(json['gamma'], 0).clamp(-100, 100).toDouble(),
        hue: _d(json['hue'], 0).clamp(-100, 100).toDouble(),
        sharpen: _d(json['sharpen'], 0).clamp(0, 1).toDouble(),
        deinterlace: _b(json['deinterlace'], false),
        toneMapping: _enum(json['toneMapping'], kToneMappingModes, 'off'),
        shaderPreset: kShaderPresets.any((s) => s.id == json['shaderPreset'])
            ? json['shaderPreset'] as String
            : 'off',
        frameSync: _b(json['frameSync'], false),
        aspectMode: kAspectModes.any((m) => m.id == json['aspectMode'])
            ? json['aspectMode'] as String
            : 'auto',
        volume: _d(json['volume'], 100).clamp(0, 100).toDouble(),
        rate: _d(json['rate'], 1.0).clamp(0.25, 4.0).toDouble(),
        pitchCorrection: _b(json['pitchCorrection'], true),
        playlistMode:
            const {'none', 'loop', 'single'}.contains(json['playlistMode'])
                ? json['playlistMode'] as String
                : 'none',
        shuffle: _b(json['shuffle'], false),
        audioDelayMs:
            _d(json['audioDelayMs'], 0).clamp(-10000, 10000).toDouble(),
        eqPreset: kEqPresets.any((e) => e.id == json['eqPreset'])
            ? json['eqPreset'] as String
            : 'off',
        loudNorm: _b(json['loudNorm'], false),
        downmixStereo: _b(json['downmixStereo'], false),
        hardwareDecode:
            _enum(json['hardwareDecode'], kHardwareDecodeModes, 'auto-safe'),
        autoSkipOnError: _b(json['autoSkipOnError'], true),
        keepScreenOn: _b(json['keepScreenOn'], true),
        preferredAudioLang: _lang(json['preferredAudioLang']),
        preferredSubtitleLang: _lang(json['preferredSubtitleLang']),
      );

  Map<String, dynamic> toJson() => {
        'resumePlayback': resumePlayback,
        'autoSubtitle': autoSubtitle,
        'skinId': skinId,
        'customSkinJson': customSkinJson,
        'language': language,
        'subtitleFontSize': subtitleFontSize,
        'subtitleBottom': subtitleBottom,
        'subtitleDelayMs': subtitleDelayMs,
        'subtitleEncoding': subtitleEncoding,
        'subtitleBold': subtitleBold,
        'subtitleColor': subtitleColor,
        'subtitleBorder': subtitleBorder,
        'subtitleFontFamily': subtitleFontFamily,
        'keepAssStyle': keepAssStyle,
        'secondarySubtitle': secondarySubtitle,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'gamma': gamma,
        'hue': hue,
        'sharpen': sharpen,
        'deinterlace': deinterlace,
        'toneMapping': toneMapping,
        'shaderPreset': shaderPreset,
        'frameSync': frameSync,
        'aspectMode': aspectMode,
        'volume': volume,
        'rate': rate,
        'pitchCorrection': pitchCorrection,
        'playlistMode': playlistMode,
        'shuffle': shuffle,
        'audioDelayMs': audioDelayMs,
        'eqPreset': eqPreset,
        'loudNorm': loudNorm,
        'downmixStereo': downmixStereo,
        'hardwareDecode': hardwareDecode,
        'autoSkipOnError': autoSkipOnError,
        'keepScreenOn': keepScreenOn,
        'preferredAudioLang': preferredAudioLang,
        'preferredSubtitleLang': preferredSubtitleLang,
      };
}
