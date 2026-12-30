part of 'player_controller.dart';

// 由 player_controller.dart 拆分：会话恢复、统计、定时保存与销毁

extension PersistenceOps on PlayerController {
  // ---------------------------------------------------------------------------
  // 生命周期
  // ---------------------------------------------------------------------------

  /// 启动时调用：恢复播放列表（暂停状态）与持久化的 mpv 参数，并启动定时保存。
  Future<void> restoreSession() async {
    if (_disposed) return;
    final seq = _openGate.begin();
    await _applyAllMpvSettings();
    if (_disposed) return;
    _ensureTicker();
    // 若启动期间用户已主动打开其他媒体（请求序号已变化），不再恢复旧队列。
    final stored = _openGate.isCurrent(seq)
        ? _storage.readPlaylist().where((p) => p.isNotEmpty).toList()
        : const <String>[];
    if (!_openGate.isCurrent(seq)) return;
    final raw = dedupePaths(stored);
    if (raw.isEmpty) {
      if (stored.isNotEmpty) _storage.writePlaylist(const <String>[]);
      return;
    }
    // 只有恢复列表里包含 MediaStore URI 时才申请媒体读取权限。
    await _ensureMediaAccess(raw);
    if (_disposed || !_openGate.isCurrent(seq)) return;
    // 异步并发检查文件是否仍存在，避免启动时在主线程逐个同步 stat。
    final exists = await Future.wait(raw.map(_pathExists));
    if (_disposed || !_openGate.isCurrent(seq)) return;
    final saved = <String>[
      for (var i = 0; i < raw.length; i++)
        if (exists[i]) raw[i],
    ];
    final dropped = raw.length - saved.length;
    if (dropped > 0) {
      _notice(trArgs('已从恢复列表移除 {0} 个不存在的文件', [dropped]));
    }
    // 清理结果写回存储，避免每次启动都重复加载/提示已不存在的条目。
    if (saved.length != stored.length || dropped > 0) {
      _storage.writePlaylist(saved);
    }
    if (saved.isEmpty) {
      _storage.writeCurrentPath('');
      return;
    }
    // 定位到上次正在播放的项；找不到（已被移除）时回到第 1 项。
    final lastPath = _storage.readCurrentPath();
    final lastIndex = lastPath.isEmpty ? -1 : saved.indexOf(lastPath);
    final start = lastIndex >= 0 ? lastIndex : 0;
    try {
      await _enqueueOpen(() async {
        if (_disposed || !_openGate.isCurrent(seq)) return;
        _skipNextPlayCount = true;
        try {
          await _player.open(
            Playlist(saved.map(_mediaOf).toList(), index: start),
            play: false,
          );
        } catch (_) {
          _skipNextPlayCount = false;
          // 某些文件可能已被移除，忽略恢复失败。
        }
        if (_disposed || !_openGate.isCurrent(seq)) return;
        await _restoreShuffleAfterOpen();
      });
    } catch (_) {
      _skipNextPlayCount = false;
    }
  }

  /// 启动 5 秒周期定时保存（幂等）；首次打开媒体或恢复会话时调用。
  void _ensureTicker() {
    if (_disposed || _ticker != null) return;
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
  }

  /// 耳机拔出 / 蓝牙断开：只暂停当前播放，不设置焦点归还后的自动恢复标记。
  Future<void> handleBecomingNoisy() async {
    if (_disposed) return;
    _lifecycle.clearInterruption();
    if (!_player.state.playing) return;
    _saveCurrentResume();
    try {
      await _player.pause();
    } catch (_) {}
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
    final liveRate = _player.state.rate;
    final temporary = _temporaryRate;
    if (temporary != null && (liveRate - temporary).abs() >= 0.01) {
      // 临时倍速已结束（或播放器速率被其他途径改写）：退出临时态，避免一直屏蔽设置页倍速修改。
      _temporaryRate = null;
    }
    final rate = _temporaryRate != null ? _settings.rate : liveRate;
    final mode =
        PlayerController._playlistModeToString(_player.state.playlistMode);
    // 随机播放状态由设置侧单一控制：打开新媒体时 media_kit 会临时重置实时
    // shuffle 状态，若把实时值写回设置会反向篡改用户的持久化选择。
    // 仅在实时状态与已保存设置确实不同时才落盘，避免每 5 秒无意义写磁盘。
    if (volume != _settings.volume ||
        rate != _settings.rate ||
        mode != _settings.playlistMode) {
      _settings = _settings.copyWith(
        volume: volume,
        rate: rate,
        playlistMode: mode,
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
    if (path.isEmpty || path == _resumeMutedPath) return;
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
