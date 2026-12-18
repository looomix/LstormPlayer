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
import 'lrc.dart';
import 'm3u.dart';
import 'media_formats.dart';
import 'mpv_conf.dart';
import 'models.dart';
import 'playback_service.dart';
import 'storage.dart';
import 'subtitle_encoding.dart';
import 'subtitle_finder.dart';
import 'subtitle_style.dart';
import 'theme.dart';
import 'l10n/l10n.dart';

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
  PlayerController({required AppStorage storage}) : _storage = storage {
    _settings = _storage.readSettings();
    _resume = _storage.readResume();
    _recent = _storage.readRecent();
    _folders = _storage.readFolders();
    _favorites = _storage.readFavorites().toSet();
    _bookmarks = _storage.readBookmarks();
    _trackMemory = _storage.readTrackMemory();
    _stats = _storage.readStats();
    _lastVolume = _settings.volume <= 0 ? 100 : _settings.volume;
    _hwDecodeMode = _settings.hardwareDecode;
    _softwareFallback = _settings.hardwareDecode == 'no';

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
      _persistPlaylist();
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
  String _lastMediaPath = '';
  int _mediaToken = 0;
  Timer? _ticker;
  Timer? _skipTimer;
  Duration? _abStart;
  Duration? _abEnd;

  // 音频焦点：记录被抢占前是否正在播放，用于焦点归还后决定是否恢复
  bool _resumeAfterInterruption = false;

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
  // 逻辑 URI / 显示名（Android content:// 兼容）
  // ---------------------------------------------------------------------------

  /// media_kit 在 Android 上会把 `content://` 规整成 `fd://<数字>`（进程内文件
  /// 描述符），该值只在当前进程有效，不能用来显示、持久化、续播或收藏。
  /// 构造 Media 时把调用方传入的原始 URI 存进 extras，统一通过 [uriOf] 取回。
  static const String _kSourceUriKey = 'lstormplayer.sourceUri';

  /// 兜底映射：规整后的播放 URI（如 `fd://123`）→ 原始逻辑 URI。
  final Map<String, String> _sourceByNormalized = <String, String>{};

  /// `content://` URI 对应的可读文件名缓存（如 `content://media/.../123` → `xxx.mp4`）。
  final Map<String, String> _displayNames = <String, String>{};
  final Set<String> _namePending = <String>{};

  Media _mediaOf(String path) {
    final m = Media(path, extras: <String, dynamic>{_kSourceUriKey: path});
    _sourceByNormalized[m.uri] = path;
    return m;
  }

  /// 取媒体对应的逻辑 URI：桌面端 / 普通路径原样返回；Android `content://`
  /// 返回原始 URI，而不是 media_kit 内部的 `fd://` 描述符。
  String uriOf(Media m) {
    final src = m.extras?[_kSourceUriKey];
    if (src is String && src.isNotEmpty) return src;
    final mapped = _sourceByNormalized[m.uri];
    if (mapped != null && mapped.isNotEmpty) return mapped;
    return m.uri;
  }

  /// 用于显示的文件名：优先使用 ContentResolver 解析出的真实文件名，
  /// 未解析到时退回 [displayNameOf]（解析成功后会异步刷新并通知界面）。
  String displayNameFor(String path) {
    if (path.isEmpty) return '';
    final cached = _displayNames[path];
    if (cached != null && cached.isNotEmpty) return cached;
    if (path.startsWith('content://') && DevicePicker.isSupported) {
      unawaited(_resolveNames(<String>[path]));
    }
    return displayNameOf(path);
  }

  Future<void> _resolveNames(List<String> paths) async {
    if (!DevicePicker.isSupported) return;
    final need = paths
        .where((p) =>
            p.startsWith('content://') &&
            !_displayNames.containsKey(p) &&
            _namePending.add(p))
        .toList();
    if (need.isEmpty) return;
    try {
      final names = await DevicePicker.displayNames(need);
      var changed = false;
      for (var i = 0; i < need.length && i < names.length; i++) {
        final n = names[i];
        if (n.isNotEmpty && _displayNames[need[i]] != n) {
          _displayNames[need[i]] = n;
          changed = true;
        }
      }
      if (changed && !_disposed) notifyListeners();
    } finally {
      _namePending.removeAll(need);
    }
  }

  // ---------------------------------------------------------------------------
  // 只读状态
  // ---------------------------------------------------------------------------

  Player get player => _player;
  VideoController get videoController => _videoController;
  AppSettings get settings => _settings;
  String? get error => _error;
  Stream<String> get notices => _notices.stream;
  bool get softwareFallback => _softwareFallback;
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
  // 生命周期
  // ---------------------------------------------------------------------------

  /// 启动时调用：恢复播放列表（暂停状态）与持久化的 mpv 参数，并启动定时保存。
  Future<void> restoreSession() async {
    await _applyAllMpvSettings();
    final saved = _storage
        .readPlaylist()
        .where((p) => p.isNotEmpty)
        .where((p) => p.contains('://') || File(p).existsSync())
        .toList();
    if (saved.isNotEmpty) {
      try {
        await _player.open(
          Playlist(saved.map(_mediaOf).toList(), index: 0),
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
    _accumulateWatchTime(const Duration(seconds: 5));
    // 同步播放器实时状态到设置（音量 / 倍速 / 循环模式）。
    // 静音（音量 0）不写回设置，避免下次启动时仍处于静音状态。
    final liveVolume = _player.state.volume;
    final volume =
        liveVolume > 0 ? liveVolume.clamp(0, 100).toDouble() : _settings.volume;
    final rate = _player.state.rate;
    final mode = _playlistModeToString(_player.state.playlistMode);
    final shuffle = _player.state.shuffle;
    // 仅在实时状态与已保存设置确实不同时才落盘，避免每 5 秒无意义写磁盘。
    if (volume != _settings.volume ||
        rate != _settings.rate ||
        mode != _settings.playlistMode ||
        shuffle != _settings.shuffle) {
      _settings = _settings.copyWith(
        volume: volume,
        rate: rate,
        playlistMode: mode,
        shuffle: shuffle,
      );
      _storage.writeSettings(_settings);
    }
  }

  void _accumulateWatchTime(Duration delta) {
    if (!_player.state.playing) return;
    final path = currentPath;
    if (path.isEmpty) return;
    final prev = _stats[path] ?? const PlayStat();
    _stats[path] =
        prev.copyWith(watchedMs: prev.watchedMs + delta.inMilliseconds);
    _storage.writeStats(_stats);
  }

  /// 立即把续播位置与设置写入磁盘（退出 / 切后台时调用）。
  Future<void> flush() async {
    if (_disposed) return;
    _saveCurrentResume();
    await _storage.writeResume(_resume);
    await _storage.writeSettings(_settings);
    await _storage.writeStats(_stats);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();
    _skipTimer?.cancel();
    _saveCurrentResume();
    _storage.writeResume(_resume);
    _storage.writeSettings(_settings);
    _storage.writeStats(_stats);
    for (final sub in _subs) {
      sub.cancel();
    }
    _player.dispose();
    _notices.close();
    PlaybackService.setScreenOn(false);
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 音频焦点（来电 / 其他 App 抢占）
  // ---------------------------------------------------------------------------

  /// 由 [PlaybackService] 在音频焦点被抢占/归还时调用。
  ///
  /// 只有「被抢占前确实在播放」时才在焦点归还后恢复播放，避免把用户手动暂停的
  /// 播放器在来电结束后意外唤醒。
  Future<void> handleAudioInterruption(bool resume) async {
    if (_disposed) return;
    if (resume) {
      final shouldResume = _resumeAfterInterruption;
      _resumeAfterInterruption = false;
      if (!shouldResume || _player.state.playing) return;
      await _player.play().catchError((_) {});
    } else {
      _resumeAfterInterruption = _player.state.playing;
      if (!_player.state.playing) return;
      await _player.pause().catchError((_) {});
    }
  }

  void _applyKeepScreenOn(bool playing) {
    if (!_settings.keepScreenOn) {
      PlaybackService.setScreenOn(false);
      return;
    }
    PlaybackService.setScreenOn(playing);
  }

  // ---------------------------------------------------------------------------
  // 媒体切换钩子：续播 / 自动字幕 / 轨道记忆 / 章节 / 歌词 / 最近 / 统计
  // ---------------------------------------------------------------------------

  void _onError(String message) {
    if (message.trim().isEmpty) return;
    final path = currentPath;
    // 1. 硬件解码失败：自动切换软解并重试当前文件（每个会话只回退一次）。
    if (!_softwareFallback &&
        _settings.hardwareDecode != 'no' &&
        _looksLikeDecodeError(message)) {
      _softwareFallback = true;
      _hwDecodeMode = 'no';
      _notice(tr('硬件解码失败，已切换软解重试'));
      unawaited(_retryCurrentWithSoftwareDecode());
      return;
    }
    // 2. 当前文件无法解码：记录失败并在开启自动跳过时跳到下一项。
    if (path.isNotEmpty) _failedPaths.add(path);
    if (_settings.autoSkipOnError && _playlistHasNext() && path.isNotEmpty) {
      _error = trArgs('无法播放：{0}（{1}）', [displayNameOf(path), message]);
      notifyListeners();
      _skipTimer?.cancel();
      _skipTimer = Timer(const Duration(milliseconds: 1200), () {
        if (_disposed) return;
        final idx = currentIndex;
        if (idx >= 0 && idx + 1 < medias.length) {
          _notice(trArgs('已跳过无法播放的文件：{0}', [displayNameOf(path)]));
          unawaited(_skipToNextPlayable());
        }
      });
      return;
    }
    _error = message;
    notifyListeners();
  }

  bool _looksLikeDecodeError(String message) {
    final m = message.toLowerCase();
    return m.contains('decode') ||
        m.contains('hwdec') ||
        m.contains('codec') ||
        m.contains('mediacodec') ||
        m.contains('d3d11') ||
        m.contains('failed to initialize video');
  }

  /// 是否存在可继续播放的下一项。
  ///
  /// 跳过本会话中已确认损坏的文件，避免自动跳过时在坏文件之间来回打转。
  bool _playlistHasNext() {
    final idx = currentIndex;
    if (idx < 0) return false;
    for (var i = idx + 1; i < medias.length; i++) {
      if (!_failedPaths.contains(pathAt(i))) return true;
    }
    return false;
  }

  /// 跳转到当前之后第一个未标记为损坏的文件。
  Future<void> _skipToNextPlayable() async {
    final idx = currentIndex;
    if (idx < 0) return;
    for (var i = idx + 1; i < medias.length; i++) {
      if (_failedPaths.contains(pathAt(i))) continue;
      await _player.jump(i);
      return;
    }
  }

  Future<void> _retryCurrentWithSoftwareDecode() async {
    final path = currentPath;
    if (path.isEmpty) return;
    final pos = _player.state.position;
    final index = currentIndex;
    // 关键：media_kit 的 open(Media) 会用单个文件替换整个播放列表。
    // 这里必须把原列表整体重新 open 并定位到当前项，避免回退软解后丢失队列。
    final playlist = List<Media>.of(medias);
    try {
      await _setMpv('hwdec', 'no');
      if (playlist.isNotEmpty && index >= 0 && index < playlist.length) {
        await _player.open(Playlist(playlist, index: index), play: true);
      } else {
        await _player.open(_mediaOf(path), play: true);
      }
      if (pos > const Duration(seconds: 1)) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!_disposed) await _player.seek(pos);
      }
    } catch (_) {
      // 重试失败则交给常规错误处理。
    }
  }

  void clearError() {
    _error = null;
    _failedPaths.clear();
    _skipTimer?.cancel();
    _skipTimer = null;
    notifyListeners();
  }

  /// 从错误状态恢复：清除错误提示并从当前位置重新加载媒体。
  /// 供播放页错误横幅的「重试」按钮使用。
  Future<void> retryCurrent() async {
    final path = currentPath;
    clearError();
    if (path.isEmpty) return;
    final index = currentIndex;
    final playlist = List<Media>.of(medias);
    _lastMediaPath = ''; // 触发续播 / 字幕 / 轨道等媒体切换钩子重新执行
    try {
      if (playlist.isNotEmpty && index >= 0 && index < playlist.length) {
        await _player.open(Playlist(playlist, index: index), play: true);
      } else {
        await _player.open(_mediaOf(path), play: true);
      }
    } catch (_) {
      _error = trArgs('重试失败，仍无法播放：{0}', [displayNameOf(path)]);
      notifyListeners();
    }
  }

  void _notice(String message) {
    if (!_notices.isClosed) _notices.add(message);
  }

  void _checkMediaChanged() {
    final path = currentPath;
    if (path.isEmpty || path == _lastMediaPath) return;
    _lastMediaPath = path;
    final token = ++_mediaToken;
    _error = null;
    _skipTimer?.cancel();
    _chapters = const [];
    _currentBookmarks = _bookmarks[path] ?? const [];
    _lyrics = const [];
    _lyricIndex = -1;
    _rotation = 0;
    _setMpv('video-rotate', '0');

    // 最近播放
    _recent.remove(path);
    _recent.insert(0, path);
    if (_recent.length > 30) _recent.removeRange(30, _recent.length);
    _storage.writeRecent(_recent);

    // 播放统计
    final prevStat = _stats[path] ?? const PlayStat();
    _stats[path] = prevStat.copyWith(
      playCount: prevStat.playCount + 1,
      lastPlayedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _storage.writeStats(_stats);
    // 刷新轨道记忆的最近使用顺序
    final tm = _trackMemory.remove(path);
    if (tm != null) _trackMemory[path] = tm;

    unawaited(_maybeResume(path, token));
    unawaited(_autoLoadSubtitle(path, token));
    unawaited(_applyRememberedTracks(path, token));
    unawaited(_loadChapters(token));
    unawaited(_loadLyrics(path, token));
    notifyListeners();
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
    if (duration > Duration.zero &&
        target >= duration - const Duration(seconds: 2)) {
      return;
    }
    await _player.seek(target);
    _notice(trArgs('已从 {0} 继续播放', [formatDuration(target)]));
  }

  /// 自动查找并加载同目录下的同名字幕（探测编码并设置 sub-codepage）。
  Future<void> _autoLoadSubtitle(String path, int token) async {
    if (!_settings.autoSubtitle) return;
    final sub = await SubtitleFinder.find(path);
    if (_disposed || token != _mediaToken || sub == null) return;
    try {
      await _applySubtitleEncodingForFile(sub);
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(Uri.file(sub).toString(), title: displayNameOf(sub)),
      );
      _recordTrackMemory(subtitleId: _player.state.track.subtitle.id);
      _notice(trArgs('已自动加载字幕：{0}', [displayNameOf(sub)]));
    } catch (_) {
      // 字幕加载失败不影响播放。
    }
  }

  /// 轨道记忆 / 语言偏好：等待轨道列表就绪后应用。
  Future<void> _applyRememberedTracks(String path, int token) async {
    Tracks tracks = _player.state.tracks;
    for (var i = 0; i < 25; i++) {
      if (tracks.audio.isNotEmpty || tracks.subtitle.isNotEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (_disposed || token != _mediaToken) return;
      tracks = _player.state.tracks;
    }
    if (_disposed || token != _mediaToken) return;
    final memory = _trackMemory[path];

    // 音轨：记忆优先，其次按语言偏好。
    if (tracks.audio.isNotEmpty) {
      AudioTrack? target;
      final savedId = memory?.audioId;
      if (savedId != null) {
        for (final t in tracks.audio) {
          if (t.id == savedId) {
            target = t;
            break;
          }
        }
      }
      target ??= _pickByLanguage(tracks.audio, _settings.preferredAudioLang);
      if (target != null && target.id != _player.state.track.audio.id) {
        try {
          await _player.setAudioTrack(target);
        } catch (_) {}
      }
    }

    // 字幕：若自动字幕已加载则尊重已有选择；否则应用记忆 / 语言偏好。
    if (tracks.subtitle.isNotEmpty && _settings.autoSubtitle) {
      final currentSub = _player.state.track.subtitle.id;
      final hasExternal = tracks.subtitle
          .any((t) => t.id == currentSub && currentSub != 'auto');
      if (!hasExternal) {
        SubtitleTrack? target;
        final savedId = memory?.subtitleId;
        if (savedId != null) {
          for (final t in tracks.subtitle) {
            if (t.id == savedId) {
              target = t;
              break;
            }
          }
        }
        target ??= _pickSubtitleByLanguage(
          tracks.subtitle,
          _settings.preferredSubtitleLang,
        );
        if (target != null && target.id != currentSub) {
          try {
            await _player.setSubtitleTrack(target);
          } catch (_) {}
        }
      }
    }
  }

  AudioTrack? _pickByLanguage(List<AudioTrack> tracks, String lang) {
    if (lang.trim().isEmpty) return null;
    final want = _normalizeLang(lang);
    for (final t in tracks) {
      if (t.language != null && _normalizeLang(t.language!) == want) return t;
    }
    return null;
  }

  SubtitleTrack? _pickSubtitleByLanguage(
    List<SubtitleTrack> tracks,
    String lang,
  ) {
    if (lang.trim().isEmpty) return null;
    final want = _normalizeLang(lang);
    for (final t in tracks) {
      if (t.language != null && _normalizeLang(t.language!) == want) return t;
    }
    return null;
  }

  String _normalizeLang(String lang) {
    final l = lang.toLowerCase().trim();
    if (l.startsWith('zh') ||
        l == 'chi' ||
        l == 'chs' ||
        l == 'cht' ||
        l == 'zho') {
      return 'zh';
    }
    if (l.startsWith('en') || l == 'eng') return 'en';
    if (l.startsWith('ja') || l == 'jpn') return 'ja';
    if (l.startsWith('ko') || l == 'kor') return 'ko';
    return l;
  }

  Future<void> _loadChapters(int token) async {
    final mpv = _mpv;
    if (mpv == null) return;
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (_disposed || token != _mediaToken) return;
      try {
        final raw = await mpv.getProperty('chapter-list');
        final parsed = parseChapters(raw);
        if (parsed.isNotEmpty) {
          if (_disposed || token != _mediaToken) return;
          _chapters = parsed;
          notifyListeners();
          return;
        }
        if (_player.state.duration > Duration.zero) break;
      } catch (_) {
        break;
      }
    }
  }

  Future<void> _loadLyrics(String path, int token) async {
    if (path.contains('://')) return;
    try {
      final sep = Platform.pathSeparator;
      final normalized = path.replaceAll('\\', sep).replaceAll('/', sep);
      final slash = normalized.lastIndexOf(sep);
      if (slash <= 0) return;
      final dirPath = normalized.substring(0, slash);
      final fileName = normalized.substring(slash + 1);
      final entries =
          await Directory(dirPath).list(followLinks: false).toList();
      final names = <String>[];
      for (final e in entries) {
        if (e is File) names.add(displayNameOf(e.path));
      }
      final lrcName = pickLrcName(fileName, names);
      if (lrcName == null) return;
      final lrcPath = '$dirPath$sep$lrcName';
      final content = decodeM3uBytes(await File(lrcPath).readAsBytes());
      final lines = parseLrc(content);
      if (_disposed || token != _mediaToken || lines.isEmpty) return;
      _lyrics = lines;
      _lyricIndex = -1;
      _onPositionForLyrics(_player.state.position);
      notifyListeners();
    } catch (_) {
      // 没有歌词或读取失败都不影响播放。
    }
  }

  void _onPositionForLyrics(Duration position) {
    if (_lyrics.isEmpty) return;
    final idx = lrcIndexAt(_lyrics, position.inMilliseconds);
    if (idx != _lyricIndex) {
      _lyricIndex = idx;
      notifyListeners();
    }
  }

  /// 手动加载 LRC 歌词文件内容。
  Future<void> loadLyricsFromFile(String path) async {
    try {
      final content = decodeM3uBytes(await File(path).readAsBytes());
      final lines = parseLrc(content);
      if (lines.isEmpty) {
        _notice(tr('歌词文件为空或格式不支持'));
        return;
      }
      _lyrics = lines;
      _lyricIndex = -1;
      _onPositionForLyrics(_player.state.position);
      notifyListeners();
      _notice(trArgs('已加载歌词：{0}', [displayNameOf(path)]));
    } catch (_) {
      _notice(tr('歌词读取失败'));
    }
  }

  void clearLyrics() {
    if (_lyrics.isEmpty) return;
    _lyrics = const [];
    _lyricIndex = -1;
    notifyListeners();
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

  /// 落盘播放列表（保留 `content://` 等虚拟 URI；本地路径原样保存）。
  ///
  /// 注意：`player.open()` 会先把 media_kit 内部 state 重置为空，等 mpv 事件
  /// 回来后才恢复；因此「刚 open 完」不能从 `player.state.playlist` 反推列表，
  /// 必须传入本次打开/排序后的确定列表，否则会把播放列表写成空数组。
  void _persistPaths(List<String> paths) {
    final clean = paths.where((p) => p.isNotEmpty).toList();
    _storage.writePlaylist(clean);
    unawaited(_resolveNames(clean));
  }

  void _persistPlaylist() => _persistPaths(medias.map(uriOf).toList());

  /// 用给定路径替换整个播放列表，并从 [index] 开始播放。
  Future<void> openPaths(List<String> paths, {int index = 0}) async {
    final valid = dedupePaths(paths);
    if (valid.isEmpty) return;
    // 去重可能删掉 index 之前的重复项：按原目标路径重新定位起始项。
    final target =
        (index >= 0 && index < paths.length) ? paths[index].trim() : '';
    final resolved = target.isEmpty ? -1 : valid.indexOf(target);
    final start = resolved >= 0
        ? resolved
        : (index < 0 ? 0 : (index >= valid.length ? valid.length - 1 : index));
    _error = null;
    _failedPaths.clear();
    _lastMediaPath = '';
    final list = valid.map(_mediaOf).toList();
    await _player.open(Playlist(list, index: start), play: true);
    _persistPaths(valid);
    notifyListeners();
  }

  /// 追加到播放列表末尾（不打断当前播放）。
  Future<void> addPaths(List<String> paths) async {
    final valid = dedupePaths(paths);
    if (valid.isEmpty) return;
    for (final path in valid) {
      await _player.add(_mediaOf(path));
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
    _chapters = const [];
    _currentBookmarks = const [];
    _lyrics = const [];
    _persistPaths(const <String>[]);
    notifyListeners();
  }

  /// 调整播放列表顺序（拖拽排序）。
  Future<void> moveInPlaylist(int from, int to) async {
    final len = medias.length;
    if (from < 0 || from >= len || to < 0 || to >= len || from == to) return;
    // media_kit 的 move(from, to) 语义：把 from 移到 to 的位置。
    await _player.move(from, to);
    _persistPlaylist();
    notifyListeners();
  }

  /// 按文件名 / 路径排序整个播放列表（保留当前播放项）。
  Future<void> sortPlaylist(PlaylistSort mode) async {
    if (mode == PlaylistSort.none || medias.length < 2) return;
    final current = currentPath;
    final sorted = sortPaths(medias.map(uriOf).toList(), mode);
    final start = sorted.indexOf(current).clamp(0, sorted.length - 1);
    final wasPlaying = _player.state.playing;
    final pos = _player.state.position;
    await _player.open(
      Playlist(sorted.map(_mediaOf).toList(), index: start),
      play: wasPlaying,
    );
    if (pos > const Duration(seconds: 1)) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!_disposed) await _player.seek(pos);
    }
    _persistPaths(sorted);
    notifyListeners();
  }

  /// 去重播放列表（保留首次出现项）。
  Future<void> dedupePlaylist() async {
    final current = currentPath;
    final before = medias.map(uriOf).toList();
    final unique = dedupePaths(before);
    if (unique.length == before.length) {
      _notice(tr('播放列表没有重复项'));
      return;
    }
    final removed = before.length - unique.length;
    final start = unique.indexOf(current).clamp(0, unique.length - 1);
    final wasPlaying = _player.state.playing;
    await _player.open(
      Playlist(unique.map(_mediaOf).toList(), index: start),
      play: wasPlaying,
    );
    _persistPaths(unique);
    notifyListeners();
    _notice(trArgs('已移除 {0} 个重复项', [removed]));
  }

  /// 移除失效的本地文件。
  Future<void> removeMissingFromPlaylist() async {
    final before = medias.map(uriOf).toList();
    final current = currentPath;
    final kept = removeMissingFiles(before, (p) => File(p).existsSync());
    if (kept.length == before.length) {
      _notice(tr('播放列表中没有失效文件'));
      return;
    }
    final removed = before.length - kept.length;
    if (kept.isEmpty) {
      await clearPlaylist();
      _notice(trArgs('已移除 {0} 个失效文件，播放列表已清空', [removed]));
      return;
    }
    final start = kept.contains(current) ? kept.indexOf(current) : 0;
    await _player.open(
      Playlist(kept.map(_mediaOf).toList(), index: start),
      play: _player.state.playing,
    );
    _persistPaths(kept);
    notifyListeners();
    _notice(trArgs('已移除 {0} 个失效文件', [removed]));
  }

  Future<void> toggleShuffle() async {
    final next = !_player.state.shuffle;
    await _player.setShuffle(next);
    _settings = _settings.copyWith(shuffle: next);
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  /// 导出当前播放列表为 M3U 文本。
  String exportM3u() =>
      buildM3u(medias.map(uriOf).toList(), nameOf: displayNameFor);

  /// 导入 M3U 文本：追加到当前播放列表（不打断播放）；列表为空时自动开始播放。
  Future<int> importM3u(String content, {String? baseDir}) async {
    final entries = parseM3u(content, baseDir: baseDir);
    final paths = entries.map((e) => e.path).toList();
    if (paths.isEmpty) {
      _notice(tr('未在 M3U 内容中解析到媒体条目'));
      return 0;
    }
    if (!hasMedia) {
      await openPaths(paths);
    } else {
      await addPaths(paths);
    }
    return paths.length;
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
    final idx = kPlaybackRates.indexWhere((r) => (r - current).abs() < 0.01);
    final next = kPlaybackRates[(idx + 1) % kPlaybackRates.length];
    return setRate(next);
  }

  Future<void> setPitchCorrection(bool enabled) async {
    _settings = _settings.copyWith(pitchCorrection: enabled);
    await _setMpv('audio-pitch-correction', enabled ? 'yes' : 'no');
    _storage.writeSettings(_settings);
    notifyListeners();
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

  Future<void> selectAudioTrack(AudioTrack track) async {
    await _player.setAudioTrack(track);
    _recordTrackMemory(audioId: track.id);
  }

  Future<void> selectSubtitleTrack(SubtitleTrack track) async {
    await _player.setSubtitleTrack(track);
    _recordTrackMemory(subtitleId: track.id);
  }

  Future<void> disableSubtitle() async {
    await _player.setSubtitleTrack(SubtitleTrack.no());
    await _setMpv('secondary-sid', 'no');
    _recordTrackMemory(subtitleId: 'no');
  }

  void _recordTrackMemory({String? audioId, String? subtitleId}) {
    final path = currentPath;
    if (path.isEmpty) return;
    final prev = _trackMemory.remove(path) ?? const TrackMemory();
    _trackMemory[path] = TrackMemory(
      audioId: audioId ?? prev.audioId,
      subtitleId: subtitleId ?? prev.subtitleId,
    );
    _storage.writeTrackMemory(_trackMemory);
  }

  /// 加载外挂字幕文件（SRT/ASS/SSA/SUB/SMI/VTT 等，由 libass 渲染）。
  ///
  /// [secondary] 为 true 时作为第二字幕加载（双语字幕），通过 mpv `secondary-sid` 叠加显示。
  Future<void> loadExternalSubtitle(String path,
      {bool secondary = false}) async {
    await _applySubtitleEncodingForFile(path);
    if (!secondary) {
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(Uri.file(path).toString(),
            title: displayNameOf(path)),
      );
      _recordTrackMemory(subtitleId: _player.state.track.subtitle.id);
      return;
    }
    final mpv = _mpv;
    if (mpv == null) return;
    final beforeIds = _player.state.tracks.subtitle.map((t) => t.id).toSet();
    try {
      // 加装为第二字幕：sub-add 添加后查找新增轨道 id 并设置 secondary-sid。
      await mpv.command(['sub-add', path]);
      String? newId;
      for (var i = 0; i < 15; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        for (final t in _player.state.tracks.subtitle) {
          if (!beforeIds.contains(t.id)) {
            newId = t.id;
            break;
          }
        }
        if (newId != null) break;
      }
      if (newId != null) {
        await _setMpv('secondary-sid', newId);
        _settings = _settings.copyWith(secondarySubtitle: true);
        await _storage.writeSettings(_settings);
        notifyListeners();
        _notice(trArgs('已加载第二字幕（双语）：{0}', [displayNameOf(path)]));
      } else {
        _notice(tr('第二字幕加载失败：未识别到新增字幕轨'));
      }
    } catch (_) {
      _notice(tr('当前平台不支持双字幕叠加'));
    }
  }

  /// 关闭 / 切换第二字幕叠加。
  Future<void> setSecondarySubtitle(bool enabled) async {
    _settings = _settings.copyWith(secondarySubtitle: enabled);
    if (!enabled) {
      await _setMpv('secondary-sid', 'no');
    } else {
      final subs = _player.state.tracks.subtitle;
      final primary = _player.state.track.subtitle.id;
      final candidate =
          subs.where((t) => t.id != primary && t.id != 'auto').toList();
      if (candidate.isNotEmpty) {
        // 优先选择与主字幕不同语言的轨道。
        final primaryLang = subs
            .where((t) => t.id == primary)
            .map((t) => _normalizeLang(t.language ?? ''))
            .firstOrNull;
        final other = candidate.firstWhere(
          (t) => _normalizeLang(t.language ?? '') != primaryLang,
          orElse: () => candidate.first,
        );
        await _setMpv('secondary-sid', other.id);
      } else {
        _notice(tr('当前媒体没有可用的第二字幕轨，可通过「加载第二字幕」添加'));
      }
    }
    await _storage.writeSettings(_settings);
    notifyListeners();
  }

  /// 设置字幕编码（auto 表示自动探测）。
  Future<void> setSubtitleEncoding(String encoding) async {
    final value = kSubtitleEncodings.contains(encoding) ? encoding : 'auto';
    _settings = _settings.copyWith(subtitleEncoding: value);
    await _setMpv('sub-codepage', _codepageValue(value));
    await _storage.writeSettings(_settings);
    notifyListeners();
  }

  String _codepageValue(String setting) => switch (setting) {
        'utf-8' => 'utf-8',
        'gb18030' => 'gb18030',
        'big5' => 'big5',
        'shift_jis' => 'shift_jis',
        _ => 'auto',
      };

  /// 读取字幕文件字节，按设置或自动探测结果设置 mpv `sub-codepage`。
  Future<void> _applySubtitleEncodingForFile(String path) async {
    var enc = _settings.subtitleEncoding;
    if (enc == 'auto') {
      try {
        final bytes = await File(path).readAsBytes();
        // 只读取前 256KB 进行探测，避免超大字幕文件占用内存。
        final sample = bytes.length > 262144 ? bytes.sublist(0, 262144) : bytes;
        final detected = detectSubtitleEncoding(sample);
        enc = encodingToSetting(detected.encoding);
      } catch (_) {
        enc = 'auto';
      }
    }
    await _setMpv('sub-codepage', _codepageValue(enc));
  }

  /// 字幕延迟（毫秒），正数表示字幕延后出现。
  Future<void> setSubtitleDelayMs(double ms) async {
    final v = ms.clamp(-30000.0, 30000.0).toDouble();
    _settings = _settings.copyWith(subtitleDelayMs: v);
    await _setMpv('sub-delay', (v / 1000).toStringAsFixed(2));
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  /// 把当前字幕样式下发给 mpv（字号 / 位置 / 粗体 / 颜色 / 描边 / 字体 / ASS 样式）。
  /// libass 渲染的字幕会即时应用；内嵌 ASS 自带样式是否保留由 [keepAssStyle] 决定。
  Future<void> _applySubtitleStyle() async {
    await _setMpv(
        'sub-font-size', _settings.subtitleFontSize.round().toString());
    await _setMpv(
      'sub-pos',
      subtitleBottomToMpvPos(_settings.subtitleBottom).round().toString(),
    );
    await _setMpv('sub-bold', subtitleBoldToMpv(_settings.subtitleBold));
    await _setMpv('sub-color', subtitleColorToMpv(_settings.subtitleColor));
    await _setMpv(
        'sub-border-size', subtitleBorderToMpv(_settings.subtitleBorder));
    await _setMpv('sub-font', subtitleFontToMpv(_settings.subtitleFontFamily));
    await _setMpv(
      'sub-ass-override',
      subtitleAssOverrideToMpv(_settings.keepAssStyle),
    );
  }

  Future<void> setSubtitleFontSize(double size) async {
    _settings = _settings.copyWith(
      subtitleFontSize: size.clamp(12.0, 48.0).toDouble(),
    );
    await _setMpv(
        'sub-font-size', _settings.subtitleFontSize.round().toString());
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setSubtitleBottom(double bottom) async {
    _settings = _settings.copyWith(
      subtitleBottom: bottom.clamp(0.0, 300.0).toDouble(),
    );
    await _setMpv(
      'sub-pos',
      subtitleBottomToMpvPos(_settings.subtitleBottom).round().toString(),
    );
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setSubtitleBold(bool bold) async {
    _settings = _settings.copyWith(subtitleBold: bold);
    await _setMpv('sub-bold', subtitleBoldToMpv(bold));
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setSubtitleColor(String hex) async {
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return;
    _settings = _settings.copyWith(subtitleColor: hex.toUpperCase());
    await _setMpv('sub-color', subtitleColorToMpv(hex));
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setSubtitleBorder(double size) async {
    _settings = _settings.copyWith(
      subtitleBorder: size.clamp(0.0, 8.0).toDouble(),
    );
    await _setMpv('sub-border-size', subtitleBorderToMpv(size));
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setSubtitleFontFamily(String family) async {
    final value = family.trim().length > 64
        ? family.trim().substring(0, 64)
        : family.trim();
    _settings = _settings.copyWith(subtitleFontFamily: value);
    await _setMpv('sub-font', subtitleFontToMpv(value));
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setKeepAssStyle(bool keep) async {
    _settings = _settings.copyWith(keepAssStyle: keep);
    await _setMpv('sub-ass-override', subtitleAssOverrideToMpv(keep));
    _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> resetSubtitleStyle() async {
    _settings = _settings.copyWith(
      subtitleFontSize: 22,
      subtitleBottom: 96,
      subtitleDelayMs: 0,
      subtitleBold: true,
      subtitleColor: 'FFFFFF',
      subtitleBorder: 3,
      subtitleFontFamily: '',
      keepAssStyle: false,
    );
    await _setMpv('sub-delay', '0.00');
    await _applySubtitleStyle();
    await _storage.writeSettings(_settings);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 音频处理：延迟 / 均衡器 / 响度归一化 / 声道下混
  // ---------------------------------------------------------------------------

  Future<void> setAudioDelayMs(double ms) async {
    final v = ms.clamp(-10000.0, 10000.0).toDouble();
    _settings = _settings.copyWith(audioDelayMs: v);
    await _setMpv('audio-delay', formatAudioDelay(v));
    await _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setEqPreset(String presetId) async {
    final valid = kEqPresets.any((e) => e.id == presetId) ? presetId : 'off';
    _settings = _settings.copyWith(eqPreset: valid);
    await _applyAudioPipeline();
    await _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setLoudNorm(bool enabled) async {
    _settings = _settings.copyWith(loudNorm: enabled);
    await _applyAudioPipeline();
    await _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> setDownmixStereo(bool enabled) async {
    _settings = _settings.copyWith(downmixStereo: enabled);
    await _applyAudioPipeline();
    await _storage.writeSettings(_settings);
    notifyListeners();
  }

  Future<void> _applyAudioPipeline() async {
    await _setMpv(
      'af',
      buildAudioFilter(
        eqPresetId: _settings.eqPreset,
        loudNorm: _settings.loudNorm,
      ),
    );
    await _setMpv(
        'audio-channels', audioChannelsValue(_settings.downmixStereo));
  }

  // ---------------------------------------------------------------------------
  // 设置 / 画质增强 / 几何变换 / HDR / 着色器 / 帧同步
  // ---------------------------------------------------------------------------

  /// 更新设置并把产生变化的参数同步给 mpv。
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
      _softwareFallback = next.hardwareDecode == 'no';
      await _setMpv('hwdec', next.hardwareDecode);
    }
    await _storage.writeSettings(next);
  }

  Future<void> applyVideoPreset(VideoPreset preset) =>
      updateSettings(_settings.applyPreset(preset));

  Future<void> resetVideoEnhancement() async {
    _rotation = 0;
    await _setMpv('video-rotate', '0');
    await updateSettings(
      _settings.copyWith(
        brightness: 0,
        contrast: 0,
        saturation: 0,
        gamma: 0,
        hue: 0,
        sharpen: 0,
        deinterlace: false,
        toneMapping: 'off',
        shaderPreset: 'off',
        frameSync: false,
        aspectMode: 'auto',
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
    final sb = StringBuffer(trArgs('已应用 {0} 项 mpv 配置', [applied]));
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
    setL10nLang(next);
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
    _rotation = (_rotation + 90) % 360;
    await _setMpv('video-rotate', _rotation.toString());
    notifyListeners();
    return _rotation;
  }

  Future<void> setRotation(int degrees) async {
    _rotation = ((degrees % 360) + 360) % 360;
    await _setMpv('video-rotate', _rotation.toString());
    notifyListeners();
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
      // 着色器写入失败时保持关闭状态，不影响正常播放。
    }
  }

  Future<void> _applyFrameSync(bool enabled) async {
    await _setMpv('video-sync', enabled ? 'display-resample' : 'audio');
    await _setMpv('interpolation', enabled ? 'yes' : 'no');
    // 关闭时必须把补帧时改过的 tscale 复原为 mpv 默认，否则会残留 oversample。
    await _setMpv('tscale', enabled ? 'oversample' : 'bilinear');
  }

  Future<void> _applyAspectMode(String mode) async {
    final value = switch (mode) {
      '16:9' => '16:9',
      '4:3' => '4:3',
      'fill' => '-1',
      _ => 'no',
    };
    await _setMpv('video-aspect-override', value);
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

  // ---------------------------------------------------------------------------
  // AB 循环（片段循环）
  // ---------------------------------------------------------------------------

  Future<void> markAbStart() async {
    _abStart = _player.state.position;
    if (_abEnd != null && _abEnd! <= _abStart!) _abEnd = null;
    notifyListeners();
    await _applyAbLoop();
  }

  Future<void> markAbEnd() async {
    if (_abStart == null) {
      _notice(tr('请先设置 A 点'));
      return;
    }
    final pos = _player.state.position;
    if (pos <= _abStart!) {
      _notice(tr('B 点必须晚于 A 点'));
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
  // 章节 / 书签
  // ---------------------------------------------------------------------------

  Future<void> seekToChapter(int index) async {
    if (index < 0 || index >= _chapters.length) return;
    await seekTo(Duration(milliseconds: _chapters[index].startMs));
  }

  Future<void> addBookmark({String note = ''}) async {
    final path = currentPath;
    if (path.isEmpty) return;
    final pos = _player.state.position;
    final list = List<Bookmark>.of(_bookmarks[path] ?? const []);
    if (list.any((b) => (b.positionMs - pos.inMilliseconds).abs() < 1000)) {
      _notice(tr('当前位置已有书签'));
      return;
    }
    list.add(
      Bookmark(
        positionMs: pos.inMilliseconds,
        note: note.trim(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    list.sort((a, b) => a.positionMs.compareTo(b.positionMs));
    _bookmarks[path] = list;
    _currentBookmarks = List.unmodifiable(list);
    await _storage.writeBookmarks(_bookmarks);
    notifyListeners();
    _notice(trArgs('已添加书签：{0}', [formatDuration(pos)]));
  }

  Future<void> removeBookmarkAt(int index) async {
    final path = currentPath;
    final list = _bookmarks[path];
    if (path.isEmpty || list == null || index < 0 || index >= list.length) {
      return;
    }
    list.removeAt(index);
    if (list.isEmpty) {
      _bookmarks.remove(path);
    }
    _currentBookmarks = List.unmodifiable(list);
    await _storage.writeBookmarks(_bookmarks);
    notifyListeners();
  }

  Future<void> seekToBookmark(int index) async {
    if (index < 0 || index >= _currentBookmarks.length) return;
    await seekTo(Duration(milliseconds: _currentBookmarks[index].positionMs));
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

  Future<void> clearStats() async {
    _stats.clear();
    await _storage.writeStats(_stats);
    notifyListeners();
  }

  /// 截取当前视频帧，返回 PNG 字节；不在播放视频时返回 null。
  Future<Uint8List?> screenshot() => _player.screenshot(format: 'image/png');

  /// 当前播放诊断文本。
  String diagnosticsText(String appVersion) => buildDiagnostics(
        settings: _settings,
        appVersion: appVersion,
        engine: engineDescription,
        mediaCount: medias.length,
        resumeCount: _resume.length,
        favoriteCount: _favorites.length,
        libraryFolderCount: _folders.length,
        bookmarkCount: bookmarkCount,
        currentMedia: currentPath,
        currentError: _error,
      );
}
