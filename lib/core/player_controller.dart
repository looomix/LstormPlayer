import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File, Platform;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';

import 'chapters.dart';
import 'device_picker.dart';
import 'eq.dart';
import 'format.dart';
import 'intent_service.dart';
import 'lrc.dart';
import 'm3u.dart';
import 'media_formats.dart';
import 'mpv_conf.dart';
import 'models.dart';
import 'playback_guards.dart';
import 'playback_service.dart';
import 'storage.dart';
import 'subtitle_encoding.dart';
import 'subtitle_finder.dart';
import 'subtitle_style.dart';
import 'theme.dart';
import 'l10n/l10n.dart';

part 'player_controller_playlist.dart';
part 'player_controller_persistence.dart';
part 'player_controller_playback.dart';
part 'player_controller_library.dart';

/// 播放速率档位（0.25x – 4.0x，覆盖慢放与快速浏览）。
const List<double> kPlaybackRates = [
  0.25,
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
  2.5,
  3.0,
  4.0,
];

/// 应用级播放器控制器：封装 media_kit（libmpv）并提供续播、字幕、画质增强、
/// 音频处理、章节/书签、统计、歌词、轨道记忆等业务能力。
///
/// 全 App 只创建一个实例（见 main.dart），首页 / 媒体库 / 播放页共享。
/// 播放列表的单一数据源是 mpv 内部的 Playlist（[player.state.playlist]）。
class PlayerController extends ChangeNotifier {
  /// media_kit 在 Android 上会把 `content://` 规整成 `fd://<数字>`（进程内文件
  /// 描述符），该值只在当前进程有效，不能用来显示、持久化、续播或收藏。
  /// 构造 Media 时把调用方传入的原始 URI 存进 extras，统一通过 [uriOf] 取回。
  static const String _kSourceUriKey = 'lstormplayer.sourceUri';

  /// 兜底映射：规整后的播放 URI（如 `fd://123`）→ 原始逻辑 URI。
  final Map<String, String> _sourceByNormalized = <String, String>{};

  /// `content://` URI 对应的可读文件名缓存（如 `content://media/.../123` → `xxx.mp4`）。
  final Map<String, String> _displayNames = <String, String>{};
  final Set<String> _namePending = <String>{};

  /// 平台解析失败后的重试节流时间：避免列表每次重建都重复发起平台查询。
  final Map<String, DateTime> _nameRetryAfter = <String, DateTime>{};
  PlayerController({required AppStorage storage}) : _storage = storage {
    _settings = _storage.readSettings();
    // 字幕延迟 / 音频延迟只对当前播放的媒体生效（换片归零），不跨会话沿用。
    if (_settings.subtitleDelayMs != 0 || _settings.audioDelayMs != 0) {
      _settings = _settings.copyWith(subtitleDelayMs: 0, audioDelayMs: 0);
    }
    _resume = _storage.readResume();
    _recent = _storage.readRecent();
    _folders = _storage.readFolders();
    _favorites = _storage.readFavorites().toSet();
    _bookmarks = _storage.readBookmarks();
    _trackMemory = _storage.readTrackMemory();
    _stats = _storage.readStats();
    _lastVolume = _settings.volume <= 0 ? 100 : _settings.volume;
    _hwDecodeMode = _settings.hardwareDecode;
    // 只有自动回退软解后才置位；用户主动选择「仅软解」不算回退。
    _softwareFallback = false;

    _player = Player(
      configuration: const PlayerConfiguration(title: 'LstormPlayer'),
    );
    _videoController = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        // 硬件解码：Windows: D3D11VA/NVDEC，Android: MediaCodec；可回退软解
        enableHardwareAcceleration: _settings.hardwareDecode != 'no',
      ),
    );

    _subs.add(_player.stream.error.listen(_onError));
    _subs.add(_player.stream.playlist.listen((_) {
      // 不在流回调里反推落盘列表：open() 期间 state 可能短暂为空。
      // 列表内容由 open/add/remove/move/sort 等操作显式持久化。
      _checkMediaChanged();
      notifyListeners();
    }));
    _subs.add(_player.stream.playing.listen((playing) {
      if (!playing) _saveCurrentResume();
      _applyKeepScreenOn(playing);
      _checkMediaChanged();
      notifyListeners();
    }));
    // 某些平台上播放列表流不会在「仅切换当前项」时重新发射，这里用时长变化兜底。
    _subs.add(_player.stream.duration.listen((_) => _checkMediaChanged()));
    // 歌词高亮跟随播放进度。
    _subs.add(_player.stream.position.listen(_onPositionForLyrics));
  }

  final AppStorage _storage;
  late final Player _player;
  late final VideoController _videoController;
  final List<StreamSubscription<dynamic>> _subs = [];
  final StreamController<String> _notices =
      StreamController<String>.broadcast();

  /// 仅在外观（皮肤 / 语言）变化时递增，避免播放状态变化带动整个 MaterialApp 重建。
  final ValueNotifier<int> appearanceRevision = ValueNotifier<int>(0);

  /// 歌词高亮行变化时递增；单独通知歌词层，避免整页重建。
  final ValueNotifier<int> lyricRevision = ValueNotifier<int>(0);

  late AppSettings _settings;
  late Map<String, ResumeEntry> _resume;
  late List<String> _recent;
  late List<String> _folders;
  late Set<String> _favorites;
  late Map<String, List<Bookmark>> _bookmarks;
  late Map<String, TrackMemory> _trackMemory;
  late Map<String, PlayStat> _stats;
  double _lastVolume = 100;

  String? _error;
  bool _disposed = false;
  bool _interruptionBusy = false;
  final PlaybackLifecyclePolicy _lifecycle = PlaybackLifecyclePolicy();
  final RequestGate _openGate = RequestGate();
  final RequestGate _trackGate = RequestGate();
  bool _softwareRetryInFlight = false;
  bool _skipNextPlayCount = false;
  String _lastMediaPath = '';
  int _mediaToken = 0;

  /// 用户主动切换音轨 / 字幕的序号：轨道记忆等延迟恢复逻辑在执行前会检查该序号，
  /// 避免覆盖用户刚做的选择。
  int _userActionEpoch = 0;
  void _markUserAction() => _userActionEpoch++;

  /// 用户主动拖动进度的序号：续播恢复只校验该序号。
  /// 与轨道序号分离，避免「刚开片就切音轨 / 加载外挂字幕」把续播位置一并取消。
  int _seekEpoch = 0;
  void _markSeekAction() => _seekEpoch++;

  /// 清空续播记录时记住当前媒体，避免定时保存立刻把它重新写回。
  String _resumeMutedPath = '';

  // 重开列表并保留当前项（排序 / 去重 / 移除失效 / 撤销移除）时，暂存需要在
  // 媒体切换钩子里恢复的会话内状态。
  bool _hasPendingReopen = false;
  int _pendingReopenRotation = 0;
  Duration? _pendingReopenAbStart;
  Duration? _pendingReopenAbEnd;
  Duration? _pendingReopenSeek;

  /// 重开当前项期间暂停媒体切换钩子，避免在 mpv 尚未装载新列表时提前触发。
  bool _suppressMediaCheck = false;

  Future<void> _openChain = Future<void>.value();
  Timer? _ticker;
  Timer? _skipTimer;

  /// 非持久化临时倍速（长按 2× 加速）；定时同步设置时跳过它，避免被误写入磁盘。
  double? _temporaryRate;
  Duration? _abStart;
  Duration? _abEnd;

  // 解码回退 / 错误跳过
  String _hwDecodeMode = 'auto-safe';
  bool _softwareFallback = false;
  final Set<String> _failedPaths = {};

  // 章节 / 书签
  List<Chapter> _chapters = const [];
  List<Bookmark> _currentBookmarks = const [];

  // 歌词
  List<LrcLine> _lyrics = const [];
  int _lyricIndex = -1;

  // 画面旋转（会话级）
  int _rotation = 0;
  int get rotation => _rotation;

  // ---------------------------------------------------------------------------
  // 只读状态
  // ---------------------------------------------------------------------------

  Player get player => _player;
  VideoController get videoController => _videoController;
  AppSettings get settings => _settings;
  String? get error => _error;
  Stream<String> get notices => _notices.stream;
  bool get softwareFallback => _softwareFallback;
  bool get isDisposed => _disposed;
  String get engineDescription =>
      'media_kit / libmpv（hwdec=$_hwDecodeMode${_softwareFallback ? '，${tr('已回退软解')}' : ''}）';

  Playlist get playlist => _player.state.playlist;
  List<Media> get medias => playlist.medias;
  int get currentIndex => playlist.index;
  bool get hasMedia => medias.isNotEmpty;
  List<String> get recentPaths => List.unmodifiable(_recent);
  List<String> get libraryFolders => List.unmodifiable(_folders);
  Set<String> get favorites => Set.unmodifiable(_favorites);
  Duration? get abStart => _abStart;
  Duration? get abEnd => _abEnd;
  List<Chapter> get chapters => _chapters;
  List<Bookmark> get bookmarksForCurrent =>
      List.unmodifiable(_currentBookmarks);
  List<LrcLine> get lyrics => _lyrics;
  int get lyricIndex => _lyricIndex;
  bool get hasLyrics => _lyrics.isNotEmpty;
  int get totalStatCount => _stats.length;

  String pathAt(int index) {
    if (index < 0 || index >= medias.length) return '';
    return uriOf(medias[index]);
  }

  String get currentPath => pathAt(currentIndex);

  bool isFavorite(String path) => _favorites.contains(path);

  ResumeEntry? resumeFor(String path) => _resume[path];

  PlayStat? statFor(String path) => _stats[path];

  /// 累计观看时长（毫秒），用于统计页。
  int get totalWatchedMs =>
      _stats.values.fold<int>(0, (sum, s) => sum + s.watchedMs);

  int get totalPlayCount =>
      _stats.values.fold<int>(0, (sum, s) => sum + s.playCount);

  int get bookmarkCount =>
      _bookmarks.values.fold<int>(0, (sum, list) => sum + list.length);

  String get latestResumePath {
    if (_recent.isEmpty) return '';
    for (final path in _recent) {
      final e = _resume[path];
      if (e != null && e.positionMs >= 5000) return path;
    }
    return '';
  }

  /// 底层 libmpv 实例；在非原生平台（Web）返回 null。
  NativePlayer? get _mpv {
    final platform = _player.platform;
    return platform is NativePlayer ? platform : null;
  }

  // ---------------------------------------------------------------------------
  // 设置 / 画质增强 / 几何变换 / HDR / 着色器 / 帧同步
  // ---------------------------------------------------------------------------

  /// 更新设置并把产生变化的参数同步给 mpv。
  Future<void> updateSettings(AppSettings next) async {
    final prev = _settings;
    _settings = next;
    if (prev.skinId != next.skinId ||
        prev.customSkinJson != next.customSkinJson ||
        prev.language != next.language) {
      if (prev.language != next.language) setL10nLang(next.language);
      appearanceRevision.value++;
    }
    notifyListeners();

    if (prev.brightness != next.brightness) {
      await _setMpv('brightness', next.brightness.round().toString());
    }
    if (prev.contrast != next.contrast) {
      await _setMpv('contrast', next.contrast.round().toString());
    }
    if (prev.saturation != next.saturation) {
      await _setMpv('saturation', next.saturation.round().toString());
    }
    if (prev.gamma != next.gamma) {
      await _setMpv('gamma', next.gamma.round().toString());
    }
    if (prev.hue != next.hue) {
      await _setMpv('hue', next.hue.round().toString());
    }
    if (prev.sharpen != next.sharpen) {
      await _applySharpen(next.sharpen);
    }
    if (prev.deinterlace != next.deinterlace) {
      await _setMpv('deinterlace', next.deinterlace ? 'yes' : 'no');
    }
    if (prev.subtitleDelayMs != next.subtitleDelayMs) {
      await _setMpv(
        'sub-delay',
        (next.subtitleDelayMs / 1000).toStringAsFixed(2),
      );
    }
    if (prev.subtitleFontSize != next.subtitleFontSize ||
        prev.subtitleBottom != next.subtitleBottom ||
        prev.subtitleBold != next.subtitleBold ||
        prev.subtitleColor != next.subtitleColor ||
        prev.subtitleBorder != next.subtitleBorder ||
        prev.subtitleFontFamily != next.subtitleFontFamily ||
        prev.keepAssStyle != next.keepAssStyle) {
      await _applySubtitleStyle();
    }
    if (prev.toneMapping != next.toneMapping) {
      await _applyToneMapping(next.toneMapping);
    }
    if (prev.shaderPreset != next.shaderPreset) {
      await _applyShaderPreset(next.shaderPreset);
    }
    if (prev.frameSync != next.frameSync) {
      await _applyFrameSync(next.frameSync);
    }
    if (prev.aspectMode != next.aspectMode) {
      await _applyAspectMode(next.aspectMode);
    }
    if (prev.audioDelayMs != next.audioDelayMs) {
      await _setMpv('audio-delay', formatAudioDelay(next.audioDelayMs));
    }
    if (prev.eqPreset != next.eqPreset ||
        prev.loudNorm != next.loudNorm ||
        prev.downmixStereo != next.downmixStereo) {
      await _applyAudioPipeline();
    }
    if (prev.pitchCorrection != next.pitchCorrection) {
      await _setMpv(
          'audio-pitch-correction', next.pitchCorrection ? 'yes' : 'no');
    }
    if (prev.keepScreenOn != next.keepScreenOn) {
      _applyKeepScreenOn(_player.state.playing);
    }
    if (prev.hardwareDecode != next.hardwareDecode) {
      _hwDecodeMode = next.hardwareDecode;
      // 用户主动改了解码模式：清除“已自动回退软解”标记，重新按所选模式运行。
      _softwareFallback = false;
      await _setMpv('hwdec', next.hardwareDecode);
    }
    if (prev.subtitleEncoding != next.subtitleEncoding) {
      await _setMpv('sub-codepage', _codepageValue(next.subtitleEncoding));
    }
    if (prev.volume != next.volume) {
      final v = next.volume.clamp(0.0, 100.0).toDouble();
      if (v > 0) _lastVolume = v;
      try {
        await _player.setVolume(v);
      } catch (_) {}
    }
    if (prev.rate != next.rate && _temporaryRate == null) {
      try {
        await _player.setRate(next.rate.clamp(0.25, 4.0).toDouble());
      } catch (_) {}
    }
    if (prev.playlistMode != next.playlistMode) {
      try {
        await _player
            .setPlaylistMode(_playlistModeFromString(next.playlistMode));
      } catch (_) {}
    }
    if (prev.shuffle != next.shuffle) {
      try {
        await _player.setShuffle(next.shuffle);
      } catch (_) {}
    }
    // 写入“最新已生效的设置”，避免连续拖动滑杆时并发的旧调用把新值覆盖成旧值。
    await _storage.writeSettings(_settings);
  }

  Future<void> applyVideoPreset(VideoPreset preset) =>
      updateSettings(_settings.applyPreset(preset));

  /// 恢复默认画质增强：只重置色彩/锐化/反交错参数。
  ///
  /// 旋转、画面比例、HDR 色调映射、着色器预设、帧同步属于独立设置，不在此处重置。
  Future<void> resetVideoEnhancement() async {
    await updateSettings(
      _settings.copyWith(
        brightness: 0,
        contrast: 0,
        saturation: 0,
        gamma: 0,
        hue: 0,
        sharpen: 0,
        deinterlace: false,
      ),
    );
  }

  /// 导入 mpv.conf 片段：只接受白名单属性，逐项下发到当前 libmpv 实例。
  ///
  /// 返回人工可读的结果摘要（接受数 / 被拒绝的键 / 非法行数）。该操作不影响
  /// 已持久化的 AppSettings，也不接管 vo/hwdec 等由 UI 控制的关键项。
  Future<String> applyMpvConf(String text) async {
    final result = parseMpvConf(text);
    final values = collapseMpvConf(result.accepted);
    var applied = 0;
    for (final entry in values.entries) {
      await _setMpv(entry.key, entry.value);
      applied++;
    }
    final sb = StringBuffer(
      trArgs('已应用 {0} 项 mpv 配置（仅本次会话生效，重启后恢复设置）', [applied]),
    );
    if (result.rejectedKeys.isNotEmpty) {
      sb.write('；${trArgs('忽略不支持项：{0}', [result.rejectedKeys.join(', ')])}');
    }
    if (result.blockedLines > 0) {
      sb.write('；${trArgs('跳过 {0} 行非法配置', [result.blockedLines])}');
    }
    final summary = sb.toString();
    _notice(summary);
    return summary;
  }

  Future<void> setSkin(String skinId) =>
      updateSettings(_settings.copyWith(skinId: skinId));

  /// 导入自定义主题（JSON 文本），成功后立即应用并持久化。
  Future<bool> importCustomTheme(String jsonText) async {
    final palette = StormPalette.tryFromJson(jsonText);
    if (palette == null) return false;
    await updateSettings(
      _settings.copyWith(
        skinId: palette.id,
        customSkinJson: jsonText,
      ),
    );
    return true;
  }

  /// 导出当前皮肤 JSON（便于分享 / 备份）。
  String exportCurrentThemeJson(StormPalette palette) =>
      jsonEncode(palette.toJson());

  Future<void> setLanguage(String lang) {
    final next = kLanguages.contains(lang) ? lang : 'zh';
    // updateSettings 检测到 language 变化时会同步 setL10nLang，无需重复调用。
    return updateSettings(_settings.copyWith(language: next));
  }

  Future<void> setAspectMode(String mode) async {
    if (!kAspectModes.any((m) => m.id == mode)) return;
    await updateSettings(_settings.copyWith(aspectMode: mode));
  }

  Future<void> setToneMapping(String mode) async {
    if (!kToneMappingModes.contains(mode)) return;
    await updateSettings(_settings.copyWith(toneMapping: mode));
  }

  Future<void> setShaderPreset(String id) async {
    if (!kShaderPresets.any((s) => s.id == id)) return;
    await updateSettings(_settings.copyWith(shaderPreset: id));
  }

  Future<void> setFrameSync(bool enabled) =>
      updateSettings(_settings.copyWith(frameSync: enabled));

  /// 旋转画面 90°（0 → 90 → 180 → 270 → 0）。
  Future<int> rotateVideo() async {
    _rotation = rotateClockwise90(_rotation);
    await _setMpv('video-rotate', _rotation.toString());
    notifyListeners();
    return _rotation;
  }

  /// 串行执行会替换/修改 mpv 播放列表的异步操作，避免两次打开操作交叉执行。
  Future<void> _enqueueOpen(Future<void> Function() action) {
    final task = _openChain.then((_) => action());
    _openChain = task.catchError((_) {});
    return task;
  }

  Future<void> _setMpv(String name, String value) async {
    final mpv = _mpv;
    if (mpv == null) return;
    try {
      await mpv.setProperty(name, value);
    } catch (_) {
      // 播放器尚未初始化完成或当前版本 mpv 不支持该属性时忽略。
    }
  }

  Future<void> _applySharpen(double amount) async {
    // mpv 新版已移除 `sharpen` 属性，改用 ffmpeg unsharp 视频滤镜。
    // 关闭时必须把 `vf` 设为空串以清空滤镜链（`lavfi=[]` 是非法滤镜图，会被 mpv 拒绝，
    // 导致旧滤镜残留无法撤销）。
    if (amount <= 0.001) {
      await _setMpv('vf', '');
    } else {
      final luma = (amount * 1.5).clamp(0.1, 2.0).toStringAsFixed(2);
      await _setMpv('vf', 'lavfi=[unsharp=5:5:$luma]');
    }
  }

  Future<void> _applyToneMapping(String mode) async {
    if (mode == 'off') {
      await _setMpv('tone-mapping', 'auto');
      await _setMpv('target-colorspace-hint', 'no');
      await _setMpv('hdr-compute-peak', 'no');
      return;
    }
    await _setMpv('target-colorspace-hint', 'yes');
    await _setMpv('tone-mapping', mode == 'auto' ? 'auto' : mode);
    await _setMpv('hdr-compute-peak', mode == 'clip' ? 'no' : 'yes');
  }

  Future<void> _applyShaderPreset(String id) async {
    final preset = kShaderPresets.firstWhere(
      (s) => s.id == id,
      orElse: () => kShaderPresets.first,
    );
    if (preset.id == 'off' || preset.source.isEmpty) {
      await _setMpv('glsl-shaders', '');
      return;
    }
    try {
      final dir = await getApplicationSupportDirectory();
      final shaderDir =
          Directory('${dir.path}${Platform.pathSeparator}shaders');
      await shaderDir.create(recursive: true);
      final file =
          File('${shaderDir.path}${Platform.pathSeparator}${preset.fileName}');
      await file.writeAsString(preset.source, flush: true);
      var path = file.path;
      if (Platform.isWindows) path = path.replaceAll('\\', '/');
      await _setMpv('glsl-shaders', path);
    } catch (_) {
      // 写入或下发失败时清空旧着色器，避免界面显示已切换/关闭但实际仍在生效。
      await _setMpv('glsl-shaders', '');
    }
  }

  Future<void> _applyFrameSync(bool enabled) async {
    await _setMpv('video-sync', enabled ? 'display-resample' : 'audio');
    await _setMpv('interpolation', enabled ? 'yes' : 'no');
    // 关闭时必须把补帧时改过的 tscale 复原为 mpv 默认，否则会残留 oversample。
    await _setMpv('tscale', enabled ? 'oversample' : 'bilinear');
  }

  Future<void> _applyAspectMode(String mode) async {
    if (mode == 'fill') {
      // mpv 的 video-aspect-override=-1 仅表示“使用容器宽高比”，并不是拉伸；
      // 真正铺满需要关闭等比缩放并恢复默认宽高比。
      await _setMpv('keepaspect', 'no');
      await _setMpv('video-aspect-override', 'no');
      return;
    }
    await _setMpv('keepaspect', 'yes');
    final value = switch (mode) {
      '16:9' => '16:9',
      '4:3' => '4:3',
      _ => 'no',
    };
    await _setMpv('video-aspect-override', value);
  }

  /// 打开新媒体后 media_kit 会把随机播放重置为关闭，这里按用户设置恢复。
  Future<void> _restoreShuffleAfterOpen() async {
    if (!_settings.shuffle || _player.state.shuffle) return;
    try {
      await _player.setShuffle(true);
    } catch (_) {
      // 恢复失败不影响播放，设置仍由 _settings 持有。
    }
  }

  Future<void> _applyAllMpvSettings() async {
    await _setMpv('hwdec', _settings.hardwareDecode);
    await _setMpv('brightness', _settings.brightness.round().toString());
    await _setMpv('contrast', _settings.contrast.round().toString());
    await _setMpv('saturation', _settings.saturation.round().toString());
    await _setMpv('gamma', _settings.gamma.round().toString());
    await _setMpv('hue', _settings.hue.round().toString());
    await _applySharpen(_settings.sharpen);
    await _setMpv('deinterlace', _settings.deinterlace ? 'yes' : 'no');
    await _setMpv(
        'sub-delay', (_settings.subtitleDelayMs / 1000).toStringAsFixed(2));
    await _setMpv('audio-delay', formatAudioDelay(_settings.audioDelayMs));
    await _setMpv('sub-codepage', _codepageValue(_settings.subtitleEncoding));
    await _applySubtitleStyle();
    await _setMpv(
        'audio-pitch-correction', _settings.pitchCorrection ? 'yes' : 'no');
    await _applyAudioPipeline();
    await _applyToneMapping(_settings.toneMapping);
    await _applyShaderPreset(_settings.shaderPreset);
    await _applyFrameSync(_settings.frameSync);
    await _applyAspectMode(_settings.aspectMode);
    try {
      await _player.setVolume(_settings.volume.clamp(0, 100).toDouble());
      await _player.setRate(_settings.rate.clamp(0.25, 4.0).toDouble());
      await _player
          .setPlaylistMode(_playlistModeFromString(_settings.playlistMode));
      if (_settings.shuffle) await _player.setShuffle(true);
    } catch (_) {
      // 忽略初始化顺序导致的异常。
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();
    _ticker = null;
    _skipTimer?.cancel();
    _skipTimer = null;
    _saveCurrentResume();
    _storage.writeSettings(_settings);
    _storage.writeStats(_stats);
    unawaited(_storage.flush());
    for (final sub in List<StreamSubscription<dynamic>>.of(_subs)) {
      unawaited(sub.cancel());
    }
    _subs.clear();
    unawaited(_player.dispose().catchError((_) {}));
    if (!_notices.isClosed) unawaited(_notices.close());
    unawaited(PlaybackService.setScreenOn(false));
    appearanceRevision.dispose();
    lyricRevision.dispose();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  static String _playlistModeToString(PlaylistMode mode) => switch (mode) {
        PlaylistMode.none => 'none',
        PlaylistMode.loop => 'loop',
        PlaylistMode.single => 'single',
      };

  static PlaylistMode _playlistModeFromString(String value) => switch (value) {
        'loop' => PlaylistMode.loop,
        'single' => PlaylistMode.single,
        _ => PlaylistMode.none,
      };
}
