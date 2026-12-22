part of 'player_controller.dart';

// 由 player_controller.dart 拆分：会话恢复、统计、定时保存与销毁

extension PersistenceOps on PlayerController {
  // ---------------------------------------------------------------------------
  // 生命周期
  // ---------------------------------------------------------------------------

  /// 启动时调用：恢复播放列表（暂停状态）与持久化的 mpv 参数，并启动定时保存。
  Future<void> restoreSession() async {
    if (_disposed) return;
    await _applyAllMpvSettings();
    if (_disposed) return;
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

  /// 应用前后台切换：切后台立即保存并释放常亮；回前台不重复恢复播放队列。
  Future<void> handleAppLifecycle(bool paused) async {
    if (_disposed) return;
    _lifecycle.setPaused(paused);
    if (paused) {
      PlaybackService.setScreenOn(false);
      await flush();
    } else {
      _applyKeepScreenOn(_player.state.playing);
    }
  }

  void _tick() {
    if (_disposed || _lifecycle.paused) return;
    _saveCurrentResume();
    _accumulateWatchTime(const Duration(seconds: 5));
    // 同步播放器实时状态到设置（音量 / 倍速 / 循环模式）。
    // 静音（音量 0）不写回设置，避免下次启动时仍处于静音状态。
    final liveVolume = _player.state.volume;
    final volume =
        liveVolume > 0 ? liveVolume.clamp(0, 100).toDouble() : _settings.volume;
    final rate = _player.state.rate;
    final mode =
        PlayerController._playlistModeToString(_player.state.playlistMode);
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
    if (_disposed) {
      await _storage.flush();
      return;
    }
    _saveCurrentResume();
    await _storage.writeResume(_resume);
    await _storage.writeSettings(_settings);
    await _storage.writeStats(_stats);
    await _storage.flush();
  }

  // ---------------------------------------------------------------------------
  // 音频焦点（来电 / 其他 App 抢占）
  // ---------------------------------------------------------------------------

  /// 由 [PlaybackService] 在音频焦点被抢占/归还时调用。
  ///
  /// 只有「被抢占前确实在播放」时才在焦点归还后恢复播放，避免把用户手动暂停的
  /// 播放器在来电结束后意外唤醒。
  Future<void> handleAudioInterruption(bool resume) async {
    if (_disposed || _interruptionBusy) return;
    _interruptionBusy = true;
    try {
      if (resume) {
        final shouldResume = _lifecycle.consumeResume(
          currentlyPlaying: _player.state.playing,
        );
        if (!shouldResume) return;
        await _player.play().catchError((_) {});
      } else {
        final wasPlaying = _player.state.playing;
        _lifecycle.onInterruption(wasPlaying);
        if (!wasPlaying) return;
        _saveCurrentResume();
        await _player.pause().catchError((_) {});
      }
    } finally {
      _interruptionBusy = false;
    }
  }

  void _applyKeepScreenOn(bool playing) {
    final on = _lifecycle.shouldKeepScreenOn(
      settingEnabled: _settings.keepScreenOn,
      playing: playing,
    );
    unawaited(PlaybackService.setScreenOn(on));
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
}
