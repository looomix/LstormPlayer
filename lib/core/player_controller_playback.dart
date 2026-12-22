part of 'player_controller.dart';

// 由 player_controller.dart 拆分：媒体切换钩子、播放控制、音轨字幕与音画调节

extension PlaybackOps on PlayerController {
  // ---------------------------------------------------------------------------
  // 媒体切换钩子：续播 / 自动字幕 / 轨道记忆 / 章节 / 歌词 / 最近 / 统计
  // ---------------------------------------------------------------------------

  void _onError(String message) {
    if (message.trim().isEmpty) return;
    final path = currentPath;
    // 1. 硬件解码失败：自动切换软解并重试当前文件（每个会话只回退一次）。
    if (!_softwareFallback &&
        !_softwareRetryInFlight &&
        _settings.hardwareDecode != 'no' &&
        _looksLikeDecodeError(message)) {
      _softwareFallback = true;
      _softwareRetryInFlight = true;
      _hwDecodeMode = 'no';
      _notice(tr('硬件解码失败，已切换软解重试'));
      unawaited(_retryCurrentWithSoftwareDecode().whenComplete(() {
        _softwareRetryInFlight = false;
      }));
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
    if (_disposed) return;
    final path = currentPath;
    if (path.isEmpty) return;
    final seq = _openGate.begin();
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
        if (!_disposed && _openGate.isCurrent(seq)) await _player.seek(pos);
      }
    } catch (_) {
      if (!_disposed && _openGate.isCurrent(seq)) {
        _error = trArgs('硬件解码与软解均失败：{0}', [displayNameOf(path)]);
        notifyListeners();
      }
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
    _abStart = null;
    _abEnd = null;
    _failedPaths.remove(path);
    _rotation = 0;
    unawaited(_setMpv('video-rotate', '0'));
    unawaited(_setMpv('ab-loop-a', 'no'));
    unawaited(_setMpv('ab-loop-b', 'no'));
    unawaited(_setMpv('secondary-sid', 'no'));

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

  Future<void> setPlaylistMode(PlaylistMode mode) async {
    await _player.setPlaylistMode(mode);
    _settings = _settings.copyWith(
      playlistMode: PlayerController._playlistModeToString(mode),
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
    if (_disposed) return;
    final seq = _trackGate.begin();
    final token = _mediaToken;
    await _player.setAudioTrack(track);
    if (_disposed || !_trackGate.isCurrent(seq) || token != _mediaToken) return;
    _recordTrackMemory(audioId: track.id);
  }

  Future<void> selectSubtitleTrack(SubtitleTrack track) async {
    if (_disposed) return;
    final seq = _trackGate.begin();
    final token = _mediaToken;
    await _player.setSubtitleTrack(track);
    if (_disposed || !_trackGate.isCurrent(seq) || token != _mediaToken) return;
    _recordTrackMemory(subtitleId: track.id);
  }

  Future<void> disableSubtitle() async {
    if (_disposed) return;
    final seq = _trackGate.begin();
    await _player.setSubtitleTrack(SubtitleTrack.no());
    await _setMpv('secondary-sid', 'no');
    if (_disposed || !_trackGate.isCurrent(seq)) return;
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
        if (_disposed) return;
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
}
