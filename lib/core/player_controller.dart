import 'dart:async';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'format.dart';
import 'media_formats.dart';
import 'models.dart';
import 'storage.dart';
import 'subtitle_finder.dart';

/// 播放速率档位（对应暴风影音「倍速播放」）。
const List<double> kPlaybackRates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

/// 应用级播放器控制器：封装 media_kit（libmpv）并提供续播、字幕、画质增强等业务能力。
///
/// 全 App 只创建一个实例（见 main.dart），首页 / 媒体库 / 播放页共享。
/// 播放列表的单一数据源是 mpv 内部的 Playlist（[player.state.playlist]）。
class PlayerController extends ChangeNotifier {
  PlayerController({required AppStorage storage}) : _storage = storage {
    _settings = _storage.readSettings();
    _resume = _storage.readResume();
    _recent = _storage.readRecent();
    _folders = _storage.readFolders();
    _favorites = _storage.readFavorites().toSet();
    _lastVolume = _settings.volume <= 0 ? 100 : _settings.volume;

    _player = Player(
      configuration: const PlayerConfiguration(title: 'StormPlayer'),
    );
    _videoController = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        // 硬件解码：Windows: D3D11VA/NVDEC，Android: MediaCodec
        enableHardwareAcceleration: true,
      ),
    );

    _subs.add(_player.stream.error.listen(_onError));
    _subs.add(_player.stream.playlist.listen((_) {
      _persistPlaylist();
      _checkMediaChanged();
      notifyListeners();
    }));
    _subs.add(_player.stream.playing.listen((_) {
      if (!_player.state.playing) _saveCurrentResume();
      _checkMediaChanged();
      notifyListeners();
    }));
    // 某些平台上播放列表流不会在「仅切换当前项」时重新发射，这里用时长变化兜底。
    _subs.add(_player.stream.duration.listen((_) => _checkMediaChanged()));
  }

  final AppStorage _storage;
  late final Player _player;
  late final VideoController _videoController;
  final List<StreamSubscription<dynamic>> _subs = [];
  final StreamController<String> _notices = StreamController<String>.broadcast();

  late AppSettings _settings;
  late Map<String, ResumeEntry> _resume;
  late List<String> _recent;
  late List<String> _folders;
  late Set<String> _favorites;
  double _lastVolume = 100;

  String? _error;
  bool _disposed = false;
  String _lastMediaPath = '';
  int _mediaToken = 0;
  Timer? _ticker;
  Duration? _abStart;
  Duration? _abEnd;

  // ---------------------------------------------------------------------------
  // 只读状态
  // ---------------------------------------------------------------------------

  Player get player => _player;
  VideoController get videoController => _videoController;
  AppSettings get settings => _settings;
  String? get error => _error;
  Stream<String> get notices => _notices.stream;

  Playlist get playlist => _player.state.playlist;
  List<Media> get medias => playlist.medias;
  int get currentIndex => playlist.index;
  bool get hasMedia => medias.isNotEmpty;
  List<String> get recentPaths => List.unmodifiable(_recent);
  List<String> get libraryFolders => List.unmodifiable(_folders);
  Set<String> get favorites => Set.unmodifiable(_favorites);
  Duration? get abStart => _abStart;
  Duration? get abEnd => _abEnd;

  String pathAt(int index) {
    if (index < 0 || index >= medias.length) return '';
    return medias[index].uri;
  }

  String get currentPath => pathAt(currentIndex);

  bool isFavorite(String path) => _favorites.contains(path);

  /// 最近一次保存的续播位置（用于首页「继续播放」卡片）。
  ResumeEntry? resumeFor(String path) => _resume[path];

  ResumeEntry? get latestResume {
    if (_recent.isEmpty) return null;
    for (final path in _recent) {
      final e = _resume[path];
      if (e != null && e.positionMs >= 5000) return e;
    }
    return null;
  }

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
  // 生命周期
  // ---------------------------------------------------------------------------

  /// 启动时调用：恢复播放列表（暂停状态）与持久化的 mpv 参数，并启动定时保存。
  Future<void> restoreSession() async {
    await _applyAllMpvSettings();
    final saved = _storage
        .readPlaylist()
        .where((p) => p.isNotEmpty && !p.contains('://'))
        .where((p) => File(p).existsSync())
        .toList();
    if (saved.isNotEmpty) {
      try {
        await _player.open(
          Playlist(saved.map(Media.new).toList(), index: 0),
          play: false,
        );
      } catch (_) {
        // 某些文件可能已被移除，忽略恢复失败。
      }
    }
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
  }

  void _tick() {
    if (_disposed) return;
    _saveCurrentResume();
    // 同步播放器实时状态到设置（音量 / 倍速 / 循环模式）。
    // 静音（音量 0）不写回设置，避免下次启动时仍处于静音状态。
    final liveVolume = _player.state.volume;
    final synced = _settings.copyWith(
      volume: liveVolume > 0
          ? liveVolume.clamp(0, 100).toDouble()
          : _settings.volume,
      rate: _player.state.rate,
      playlistMode: _playlistModeToString(_player.state.playlistMode),
    );
    _settings = synced;
    _storage.writeSettings(synced);
  }

  /// 立即把续播位置与设置写入磁盘（退出 / 切后台时调用）。
  Future<void> flush() async {
    if (_disposed) return;
    _saveCurrentResume();
    await _storage.writeResume(_resume);
    await _storage.writeSettings(_settings);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();
    _saveCurrentResume();
    _storage.writeResume(_resume);
    _storage.writeSettings(_settings);
    for (final sub in _subs) {
      sub.cancel();
    }
    _player.dispose();
    _notices.close();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 媒体切换钩子：续播 / 自动字幕 / 最近播放
  // ---------------------------------------------------------------------------

  void _onError(String message) {
    _error = message;
    notifyListeners();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  void _notice(String message) {
    if (!_notices.isClosed) _notices.add(message);
  }

  void _checkMediaChanged() {
    final path = currentPath;
    if (path.isEmpty || path == _lastMediaPath) return;
    _lastMediaPath = path;
    final token = ++_mediaToken;

    // 最近播放
    _recent.remove(path);
    _recent.insert(0, path);
    if (_recent.length > 30) _recent.removeRange(30, _recent.length);
    _storage.writeRecent(_recent);

    unawaited(_maybeResume(path, token));
    unawaited(_autoLoadSubtitle(path, token));
  }

  /// 若该媒体有有效续播记录，等时长就绪后跳转到上次位置。
  Future<void> _maybeResume(String path, int token) async {
    if (!_settings.resumePlayback) return;
    final entry = _resume[path];
    if (entry == null || entry.positionMs < 5000) return;
    if (entry.durationMs > 0 && entry.positionMs >= entry.durationMs - 5000) {
      return;
    }
    // 等待 mpv 加载出时长（最多 3 秒）。
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (_disposed || token != _mediaToken) return;
      if (_player.state.duration > Duration.zero) break;
    }
    if (_disposed || token != _mediaToken) return;
    final duration = _player.state.duration;
    final target = Duration(milliseconds: entry.positionMs);
    if (duration > Duration.zero && target >= duration - const Duration(seconds: 2)) {
      return;
    }
    await _player.seek(target);
    _notice('已从 ${formatDuration(target)} 继续播放');
  }

  /// 自动查找并加载同目录下的同名字幕。
  Future<void> _autoLoadSubtitle(String path, int token) async {
    if (!_settings.autoSubtitle) return;
    final sub = await SubtitleFinder.find(path);
    if (_disposed || token != _mediaToken || sub == null) return;
    try {
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(Uri.file(sub).toString(), title: displayNameOf(sub)),
      );
      _notice('已自动加载字幕：${displayNameOf(sub)}');
    } catch (_) {
      // 字幕加载失败不影响播放。
    }
  }

  void _saveCurrentResume() {
    final path = currentPath;
    if (path.isEmpty) return;
    final pos = _player.state.position;
    final dur = _player.state.duration;
    if (dur <= Duration.zero) return;
    if (pos < const Duration(seconds: 1)) return;
    if (pos >= dur - const Duration(seconds: 3)) {
      // 已接近结尾，视为看完：清除续播点。
      if (_resume.remove(path) != null) _storage.writeResume(_resume);
      return;
    }
    _resume[path] = ResumeEntry(
      positionMs: pos.inMilliseconds,
      durationMs: dur.inMilliseconds,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _storage.writeResume(_resume);
  }

  // ---------------------------------------------------------------------------
  // 播放列表
  // ---------------------------------------------------------------------------

  void _persistPlaylist() {
    final paths = medias
        .map((m) => m.uri)
        .where((p) => p.isNotEmpty && !p.contains('://'))
        .toList();
    _storage.writePlaylist(paths);
  }

  /// 用给定路径替换整个播放列表，并从 [index] 开始播放。
  Future<void> openPaths(List<String> paths, {int index = 0}) async {
    final valid = paths.where((p) => p.trim().isNotEmpty).toList();
    if (valid.isEmpty) return;
    _error = null;
    _lastMediaPath = '';
    final list = valid.map(Media.new).toList();
    final start =
        index < 0 ? 0 : (index >= list.length ? list.length - 1 : index);
    await _player.open(Playlist(list, index: start), play: true);
    _persistPlaylist();
    notifyListeners();
  }

  /// 追加到播放列表末尾（不打断当前播放）。
  Future<void> addPaths(List<String> paths) async {
    final valid = paths.where((p) => p.trim().isNotEmpty).toList();
    if (valid.isEmpty) return;
    for (final path in valid) {
      await _player.add(Media(path));
    }
    if (!_player.state.playing && medias.length == valid.length) {
      await _player.play();
    }
    _persistPlaylist();
    notifyListeners();
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= medias.length) return;
    _error = null;
    await _player.jump(index);
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= medias.length) return;
    if (index == currentIndex) {
      _resume.remove(pathAt(index));
    }
    await _player.remove(index);
    _persistPlaylist();
    notifyListeners();
  }

  Future<void> clearPlaylist() async {
    await _player.stop();
    for (var i = medias.length - 1; i >= 0; i--) {
      await _player.remove(i);
    }
    _lastMediaPath = '';
    _mediaToken++;
    _error = null;
    _persistPlaylist();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 播放控制
  // ---------------------------------------------------------------------------

  Future<void> togglePlay() => _player.playOrPause();

  Future<void> seekTo(Duration position) => _player.seek(position);

  /// 相对当前位置跳转 [delta]，结果夹在 [0, duration] 之间。
  Future<void> seekBy(Duration delta) {
    final duration = _player.state.duration;
    var target = _player.state.position + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration;
    return _player.seek(target);
  }

  Future<void> setRate(double rate) async {
    final r = rate.clamp(0.25, 4.0).toDouble();
    await _player.setRate(r);
    _settings = _settings.copyWith(rate: r);
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  /// 在 [kPlaybackRates] 中循环切换倍速。
  Future<void> cycleRate() {
    final current = _player.state.rate;
    final idx =
        kPlaybackRates.indexWhere((r) => (r - current).abs() < 0.01);
    final next = kPlaybackRates[(idx + 1) % kPlaybackRates.length];
    return setRate(next);
  }

  Future<void> setVolume(double volume) async {
    final v = volume.clamp(0.0, 100.0).toDouble();
    await _player.setVolume(v);
    notifyListeners();
  }

  Future<void> adjustVolume(double delta) =>
      setVolume(_player.state.volume + delta);

  Future<void> toggleMute() async {
    final volume = _player.state.volume;
    if (volume > 0) {
      _lastVolume = volume;
      await _player.setVolume(0);
    } else {
      await _player.setVolume(_lastVolume <= 0 ? 100 : _lastVolume);
    }
    notifyListeners();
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

  Future<void> setPlaylistMode(PlaylistMode mode) async {
    await _player.setPlaylistMode(mode);
    _settings = _settings.copyWith(
      playlistMode: _playlistModeToString(mode),
    );
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  /// 在 顺序 → 列表循环 → 单曲循环 之间循环切换。
  Future<void> cyclePlaylistMode() {
    final next = switch (_player.state.playlistMode) {
      PlaylistMode.none => PlaylistMode.loop,
      PlaylistMode.loop => PlaylistMode.single,
      PlaylistMode.single => PlaylistMode.none,
    };
    return setPlaylistMode(next);
  }

  // ---------------------------------------------------------------------------
  // 音轨 / 字幕
  // ---------------------------------------------------------------------------

  Future<void> selectAudioTrack(AudioTrack track) =>
      _player.setAudioTrack(track);

  Future<void> selectSubtitleTrack(SubtitleTrack track) =>
      _player.setSubtitleTrack(track);

  Future<void> disableSubtitle() =>
      _player.setSubtitleTrack(SubtitleTrack.no());

  /// 加载外挂字幕文件（SRT/ASS/SSA/SUB/SMI/VTT 等，由 libass 渲染）。
  Future<void> loadExternalSubtitle(String path) async {
    await _player.setSubtitleTrack(
      SubtitleTrack.uri(
        Uri.file(path).toString(),
        title: displayNameOf(path),
      ),
    );
  }

  /// 字幕延迟（毫秒），正数表示字幕延后出现。
  Future<void> setSubtitleDelayMs(double ms) async {
    final v = ms.clamp(-30000.0, 30000.0).toDouble();
    _settings = _settings.copyWith(subtitleDelayMs: v);
    await _setMpv('sub-delay', (v / 1000).toStringAsFixed(2));
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setSubtitleFontSize(double size) async {
    _settings = _settings.copyWith(
      subtitleFontSize: size.clamp(12.0, 48.0).toDouble(),
    );
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setSubtitleBottom(double bottom) async {
    _settings = _settings.copyWith(
      subtitleBottom: bottom.clamp(0.0, 300.0).toDouble(),
    );
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> resetSubtitleStyle() async {
    _settings = _settings.copyWith(
      subtitleFontSize: 22,
      subtitleBottom: 96,
      subtitleDelayMs: 0,
    );
    await _setMpv('sub-delay', '0.00');
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 设置 / 画质增强（P4）
  // ---------------------------------------------------------------------------

  /// 更新设置并把产生变化的视频参数同步给 mpv。
  Future<void> updateSettings(AppSettings next) async {
    final prev = _settings;
    _settings = next;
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
    if (prev.sharpen != next.sharpen) {
      await _setMpv('sharpen', next.sharpen.toStringAsFixed(2));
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
    await _storage.writeSettings(next);
  }

  Future<void> applyVideoPreset(VideoPreset preset) =>
      updateSettings(_settings.applyPreset(preset));

  Future<void> resetVideoEnhancement() async {
    await updateSettings(
      _settings.copyWith(
        brightness: 0,
        contrast: 0,
        saturation: 0,
        gamma: 0,
        sharpen: 0,
        deinterlace: false,
      ),
    );
  }

  Future<void> setSkin(String skinId) =>
      updateSettings(_settings.copyWith(skinId: skinId));

  Future<void> _setMpv(String name, String value) async {
    final mpv = _mpv;
    if (mpv == null) return;
    try {
      await mpv.setProperty(name, value);
    } catch (_) {
      // 播放器尚未初始化完成或平台不支持时忽略。
    }
  }

  Future<void> _applyAllMpvSettings() async {
    await _setMpv('brightness', _settings.brightness.round().toString());
    await _setMpv('contrast', _settings.contrast.round().toString());
    await _setMpv('saturation', _settings.saturation.round().toString());
    await _setMpv('gamma', _settings.gamma.round().toString());
    await _setMpv('sharpen', _settings.sharpen.toStringAsFixed(2));
    await _setMpv('deinterlace', _settings.deinterlace ? 'yes' : 'no');
    await _setMpv(
      'sub-delay',
      (_settings.subtitleDelayMs / 1000).toStringAsFixed(2),
    );
    try {
      await _player.setVolume(_settings.volume.clamp(0, 100).toDouble());
      await _player.setRate(_settings.rate.clamp(0.25, 4.0).toDouble());
      await _player.setPlaylistMode(
        _playlistModeFromString(_settings.playlistMode),
      );
    } catch (_) {
      // 忽略初始化顺序导致的异常。
    }
  }

  // ---------------------------------------------------------------------------
  // AB 循环（P4 片段循环）
  // ---------------------------------------------------------------------------

  Future<void> markAbStart() async {
    _abStart = _player.state.position;
    if (_abEnd != null && _abEnd! <= _abStart!) _abEnd = null;
    notifyListeners();
    await _applyAbLoop();
  }

  Future<void> markAbEnd() async {
    if (_abStart == null) {
      _notice('请先设置 A 点');
      return;
    }
    final pos = _player.state.position;
    if (pos <= _abStart!) {
      _notice('B 点必须晚于 A 点');
      return;
    }
    _abEnd = pos;
    notifyListeners();
    await _applyAbLoop();
  }

  Future<void> clearAbLoop() async {
    if (_abStart == null && _abEnd == null) return;
    _abStart = null;
    _abEnd = null;
    notifyListeners();
    await _applyAbLoop();
  }

  Future<void> _applyAbLoop() async {
    String fmt(Duration? d) =>
        d == null ? 'no' : (d.inMilliseconds / 1000).toStringAsFixed(2);
    await _setMpv('ab-loop-a', fmt(_abStart));
    await _setMpv('ab-loop-b', fmt(_abEnd));
  }

  // ---------------------------------------------------------------------------
  // 媒体库：文件夹 / 收藏
  // ---------------------------------------------------------------------------

  Future<void> addLibraryFolder(String path) async {
    if (path.isEmpty || _folders.contains(path)) return;
    _folders.add(path);
    await _storage.writeFolders(_folders);
    notifyListeners();
  }

  Future<void> removeLibraryFolder(String path) async {
    if (_folders.remove(path)) {
      await _storage.writeFolders(_folders);
      notifyListeners();
    }
  }

  Future<void> toggleFavorite(String path) async {
    if (path.isEmpty) return;
    if (_favorites.contains(path)) {
      _favorites.remove(path);
    } else {
      _favorites.add(path);
    }
    await _storage.writeFavorites(_favorites.toList());
    notifyListeners();
  }

  Future<void> clearResumeHistory() async {
    _resume.clear();
    await _storage.writeResume(_resume);
    notifyListeners();
  }

  Future<void> clearRecent() async {
    _recent.clear();
    await _storage.writeRecent(_recent);
    notifyListeners();
  }

  /// 截取当前视频帧，返回 PNG 字节；不在播放视频时返回 null。
  Future<Uint8List?> screenshot() => _player.screenshot(format: 'image/png');
}