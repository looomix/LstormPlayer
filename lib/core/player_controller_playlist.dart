part of 'player_controller.dart';

// 由 player_controller.dart 拆分：播放列表与逻辑 URI（Android content:// 兼容）

extension PlaylistOps on PlayerController {
  // ---------------------------------------------------------------------------
  // 逻辑 URI / 显示名（Android content:// 兼容）
  // ---------------------------------------------------------------------------

  Media _mediaOf(String path) {
    if (_sourceByNormalized.length > 800) _sourceByNormalized.clear();
    final m = Media(path,
        extras: <String, dynamic>{PlayerController._kSourceUriKey: path});
    _sourceByNormalized[m.uri] = path;
    return m;
  }

  /// 取媒体对应的逻辑 URI：桌面端 / 普通路径原样返回；Android `content://`
  /// 返回原始 URI，而不是 media_kit 内部的 `fd://` 描述符。
  String uriOf(Media m) {
    final src = m.extras?[PlayerController._kSourceUriKey];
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
    final now = DateTime.now();
    // 清理已过期的重试节流记录，避免 Map 无限增长。
    if (_nameRetryAfter.length > 200) {
      _nameRetryAfter.removeWhere((_, until) => !until.isAfter(now));
    }
    final need = <String>[];
    for (final p in paths) {
      if (!p.startsWith('content://') || _displayNames.containsKey(p)) continue;
      if (_namePending.contains(p)) continue;
      final retryAt = _nameRetryAfter[p];
      if (retryAt != null && retryAt.isAfter(now)) continue;
      need.add(p);
    }
    if (need.isEmpty) return;
    _namePending.addAll(need);
    try {
      final names = await DevicePicker.displayNames(need);
      var changed = false;
      for (var i = 0; i < need.length && i < names.length; i++) {
        final n = names[i];
        if (n.isNotEmpty) {
          _nameRetryAfter.remove(need[i]);
          if (_displayNames[need[i]] != n) {
            _displayNames[need[i]] = n;
            changed = true;
          }
        } else {
          // 解析失败（可能是权限尚未授予）：节流一段时间再重试，不阻塞界面逐帧查询。
          _nameRetryAfter[need[i]] = now.add(const Duration(seconds: 15));
        }
      }
      if (_displayNames.length > 600) {
        // 超出上限时只淘汰最旧的非当前项，保留已解析结果，避免下次重建又重复查询。
        final needSet = need.toSet();
        final excess = _displayNames.length - 500;
        final remove = <String>[];
        for (final k in _displayNames.keys) {
          if (remove.length >= excess) break;
          if (!needSet.contains(k)) remove.add(k);
        }
        for (final k in remove) {
          _displayNames.remove(k);
        }
      }
      if (changed && !_disposed) notifyListeners();
    } catch (_) {
      // 平台查询失败（权限撤销 / provider 异常）时保持回退名称，并按节流间隔重试。
      for (final p in need) {
        _nameRetryAfter[p] = now.add(const Duration(seconds: 15));
      }
    } finally {
      _namePending.removeAll(need);
    }
  }

  /// Android MediaStore 的 `content://media/...` URI 需要读取媒体权限；
  /// SAF 选择器返回的文档 URI 自带持久化授权，不依赖该权限。
  bool _needsMediaPermission(String path) =>
      path.startsWith('content://media/');

  /// 仅当路径列表里确有 MediaStore URI 时才申请媒体读取权限，避免首次启动
  /// 就无条件弹出系统权限框。
  Future<void> _ensureMediaAccess(Iterable<String> paths) async {
    if (!DevicePicker.isSupported) return;
    if (!paths.any(_needsMediaPermission)) return;
    try {
      await DevicePicker.ensureMediaPermissions();
    } catch (_) {
      // 权限申请失败时继续尝试打开，由错误横幅提示具体失败原因。
    }
  }

  Future<bool> _pathExists(String path) async {
    if (path.isEmpty) return false;
    var local = path;
    if (path.startsWith('file://')) {
      try {
        local = Uri.parse(path).toFilePath();
      } catch (_) {
        return false;
      }
    }
    if (local.contains('://')) return true;
    try {
      return await File(local).exists();
    } catch (_) {
      return false;
    }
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
    final seq = _openGate.begin();
    _skipNextPlayCount = false;
    _error = null;
    _failedPaths.clear();
    _resumeMutedPath = '';
    _hasPendingReopen = false;
    _suppressMediaCheck = false;
    _lastMediaPath = '';
    final list = valid.map(_mediaOf).toList();
    await _ensureMediaAccess(valid);
    if (_disposed || !_openGate.isCurrent(seq)) return;
    _ensureTicker();
    try {
      await _enqueueOpen(() async {
        if (_disposed || !_openGate.isCurrent(seq)) return;
        await _player.open(Playlist(list, index: start), play: true);
        if (_disposed || !_openGate.isCurrent(seq)) return;
        await _restoreShuffleAfterOpen();
        if (_disposed || !_openGate.isCurrent(seq)) return;
        _persistPaths(valid);
        notifyListeners();
      });
    } catch (e) {
      if (!_disposed && _openGate.isCurrent(seq)) {
        _error = trArgs('打开失败：{0}', [e.toString()]);
        notifyListeners();
      }
    }
  }

  /// 追加到播放列表末尾（不打断当前播放）。
  Future<void> addPaths(List<String> paths) async {
    final valid = dedupePaths(paths);
    if (valid.isEmpty) return;
    await _enqueueOpen(() async {
      if (_disposed) return;
      // open() 刚完成时 mpv 事件可能尚未把新列表回写到 state，此时读取刚持久化的
      // 播放列表作为逻辑基线，避免追加操作覆盖掉刚打开的队列。
      var before = medias.map(uriOf).toList();
      if (before.isEmpty) before = _storage.readPlaylist();
      for (final path in valid) {
        await _player.add(_mediaOf(path));
      }
      if (before.isEmpty && !_player.state.playing) {
        await _player.play();
      }
      _persistPaths([...before, ...valid]);
      notifyListeners();
    });
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= medias.length) return;
    final seq = _openGate.begin();
    _error = null;
    await _enqueueOpen(() async {
      if (_disposed || !_openGate.isCurrent(seq)) return;
      if (index < 0 || index >= medias.length) return;
      await _player.jump(index);
    });
  }

  Future<void> removeAt(int index) async {
    await _enqueueOpen(() async {
      if (_disposed) return;
      final before = medias.map(uriOf).toList();
      if (index < 0 || index >= before.length) return;
      final path = before[index];
      if (index == currentIndex && _resume.remove(path) != null) {
        _storage.writeResume(_resume);
      }
      await _player.remove(index);
      final remaining = List<String>.of(before)..removeAt(index);
      if (remaining.isEmpty) {
        _resetCurrentMediaState();
      }
      _persistPaths(remaining);
      notifyListeners();
    });
  }

  void _resetCurrentMediaState() {
    _skipTimer?.cancel();
    _skipTimer = null;
    _lastMediaPath = '';
    _mediaToken++;
    _error = null;
    _chapters = const [];
    _currentBookmarks = const [];
    _lyrics = const [];
    _lyricIndex = -1;
    _abStart = null;
    _abEnd = null;
    _rotation = 0;
    _temporaryRate = null;
    if ((_player.state.rate - _settings.rate).abs() >= 0.01) {
      unawaited(_player.setRate(_settings.rate).catchError((_) {}));
    }
    _failedPaths.clear();
    _resumeMutedPath = '';
    _hasPendingReopen = false;
    _suppressMediaCheck = false;
    _pendingReopenRotation = 0;
    _pendingReopenAbStart = null;
    _pendingReopenAbEnd = null;
    _pendingReopenSeek = null;
    _storage.writeCurrentPath('');
    // 延迟与双字幕属于“仅当前媒体生效”的临时设置；清空列表后一并复位，
    // 避免没有媒体时设置页仍显示上一个媒体的状态。
    if (_settings.subtitleDelayMs != 0 ||
        _settings.audioDelayMs != 0 ||
        _settings.secondarySubtitle) {
      _settings = _settings.copyWith(
        subtitleDelayMs: 0,
        audioDelayMs: 0,
        secondarySubtitle: false,
      );
      _storage.writeSettings(_settings);
    }
  }

  Future<void> _clearPlaylistInternal() async {
    _skipTimer?.cancel();
    _skipTimer = null;
    // media_kit 的 stop() 会向 mpv 发送 playlist-clear 并重置 state.playlist，
    // 因此无需再逐项 remove。
    await _player.stop();
    _resetCurrentMediaState();
    _persistPaths(const <String>[]);
    notifyListeners();
  }

  Future<void> clearPlaylist() async {
    _openGate.invalidate();
    await _enqueueOpen(() async {
      if (_disposed) return;
      await _clearPlaylistInternal();
    });
  }

  /// 调整播放列表顺序（拖拽排序）。
  Future<void> moveInPlaylist(int from, int to) async {
    await _enqueueOpen(() async {
      if (_disposed) return;
      final len = medias.length;
      if (from < 0 || from >= len || to < 0 || to >= len || from == to) return;
      // 拖拽回调给的是移除源项后的最终索引，mpv 的 to 是原列表中的占位索引。
      await _player.move(from, playlistMoveTargetIndex(from, to));
      _persistPlaylist();
      notifyListeners();
    });
  }

  /// 用整理后的列表重开播放器，并尽量保持「当前项与原播放位置」。
  ///
  /// - 当前项未变时：`_checkMediaChanged` 不会再次触发，需要手动 seek 回原位置；
  /// - 当前项被移除时：新列表首项与旧当前项不同，媒体切换钩子会正常触发。
  Future<void> _reopenPreserving({
    required List<String> paths,
    required int start,
    required String previousCurrent,
    required bool wasPlaying,
    required Duration pos,
    required int seq,
  }) async {
    if (_disposed || !_openGate.isCurrent(seq)) return;
    final sameCurrent = previousCurrent == paths[start];
    if (sameCurrent) {
      // 重开同一文件会清空 mpv 的轨道 / 外挂字幕状态。open 期间暂缓媒体切换
      // 钩子，完成后清空 _lastMediaPath 并手动触发一次，让自动字幕、轨道记忆、
      // 章节、歌词重新执行，且不重复累计播放次数；会话内的旋转 / AB 循环 /
      // 精确进度由 _maybeResume 的挂起状态恢复。
      _suppressMediaCheck = true;
      _skipNextPlayCount = true;
      _hasPendingReopen = true;
      _pendingReopenRotation = _rotation;
      _pendingReopenAbStart = _abStart;
      _pendingReopenAbEnd = _abEnd;
      _pendingReopenSeek = pos;
    }
    try {
      await _player.open(
        Playlist(paths.map(_mediaOf).toList(), index: start),
        play: wasPlaying,
      );
    } catch (_) {
      if (sameCurrent) {
        _suppressMediaCheck = false;
        _hasPendingReopen = false;
        _skipNextPlayCount = false;
        _pendingReopenRotation = 0;
        _pendingReopenAbStart = null;
        _pendingReopenAbEnd = null;
        _pendingReopenSeek = null;
      }
      rethrow;
    }
    if (sameCurrent) {
      _suppressMediaCheck = false;
      if (_disposed || !_openGate.isCurrent(seq)) {
        // 本次重开已被更新的操作取代：复位跳过统计标记，避免影响下一条新打开的媒体。
        _skipNextPlayCount = false;
        _hasPendingReopen = false;
        _pendingReopenRotation = 0;
        _pendingReopenAbStart = null;
        _pendingReopenAbEnd = null;
        _pendingReopenSeek = null;
        return;
      }
      _lastMediaPath = '';
      _checkMediaChanged();
    }
    if (_disposed || !_openGate.isCurrent(seq)) return;
    await _restoreShuffleAfterOpen();
    if (_disposed || !_openGate.isCurrent(seq)) return;
    _persistPaths(paths);
    notifyListeners();
  }

  /// 按文件名 / 路径排序整个播放列表（保留当前播放项）。
  Future<void> sortPlaylist(PlaylistSort mode) async {
    if (mode == PlaylistSort.none || medias.length < 2) return;
    await _enqueueOpen(() async {
      if (_disposed || mode == PlaylistSort.none || medias.length < 2) return;
      final seq = _openGate.begin();
      final before = medias.map(uriOf).toList();
      final sorted = sortPaths(before, mode);
      final current = currentPath;
      final start = sorted.indexOf(current).clamp(0, sorted.length - 1);
      await _reopenPreserving(
        paths: sorted,
        start: start,
        previousCurrent: current,
        wasPlaying: _player.state.playing,
        pos: _player.state.position,
        seq: seq,
      );
    });
  }

  /// 去重播放列表（保留首次出现项）。
  Future<void> dedupePlaylist() async {
    await _enqueueOpen(() async {
      if (_disposed) return;
      final before = medias.map(uriOf).toList();
      final unique = dedupePaths(before);
      if (unique.length == before.length) {
        _notice(tr('播放列表没有重复项'));
        return;
      }
      final seq = _openGate.begin();
      final removed = before.length - unique.length;
      final current = currentPath;
      final start = unique.indexOf(current).clamp(0, unique.length - 1);
      await _reopenPreserving(
        paths: unique,
        start: start,
        previousCurrent: current,
        wasPlaying: _player.state.playing,
        pos: _player.state.position,
        seq: seq,
      );
      if (_disposed || !_openGate.isCurrent(seq)) return;
      _notice(trArgs('已移除 {0} 个重复项', [removed]));
    });
  }

  /// 移除失效的本地文件（`content://` 等虚拟 URI 不在此处判定失效）。
  Future<void> removeMissingFromPlaylist() async {
    await _enqueueOpen(() async {
      if (_disposed) return;
      // 先占位请求序号：异步 stat 期间如果用户打开了新文件，旧请求必须让位，
      // 不能反过来覆盖用户的新打开操作。
      final seq = _openGate.begin();
      final before = medias.map(uriOf).toList();
      // 异步并发检查文件是否存在，避免在主线程对上千条路径逐个同步 stat。
      final exists = await Future.wait(before.map(_pathExists));
      if (_disposed || !_openGate.isCurrent(seq)) return;
      final existMap = <String, bool>{
        for (var i = 0; i < before.length; i++) before[i]: exists[i],
      };
      final kept = removeMissingFiles(before, (p) => existMap[p] ?? true);
      if (kept.length == before.length) {
        _notice(tr('播放列表中没有失效文件'));
        return;
      }
      final removed = before.length - kept.length;
      final current = currentPath;
      if (kept.isEmpty) {
        await _clearPlaylistInternal();
        if (!_disposed && _openGate.isCurrent(seq)) {
          _notice(trArgs('已移除 {0} 个失效文件，播放列表已清空', [removed]));
        }
        return;
      }
      final start = kept.contains(current) ? kept.indexOf(current) : 0;
      await _reopenPreserving(
        paths: kept,
        start: start,
        previousCurrent: current,
        wasPlaying: _player.state.playing,
        pos: _player.state.position,
        seq: seq,
      );
      if (_disposed || !_openGate.isCurrent(seq)) return;
      _notice(trArgs('已移除 {0} 个失效文件', [removed]));
    });
  }

  /// 把指定路径插回列表的 [index] 位置（用于「移除」后的撤销操作）。
  ///
  /// 会保持当前播放项与播放位置不变；列表原为空时以暂停状态恢复，不自动播放。
  Future<void> insertPathAt(int index, String path) async {
    final p = path.trim();
    if (p.isEmpty) return;
    await _enqueueOpen(() async {
      if (_disposed) return;
      final before = medias.map(uriOf).toList();
      if (before.contains(p)) return;
      final at = index.clamp(0, before.length);
      final next = List<String>.of(before)..insert(at, p);
      final seq = _openGate.begin();
      if (before.isEmpty) {
        _skipNextPlayCount = true;
        try {
          await _player.open(
            Playlist(next.map(_mediaOf).toList(), index: at),
            play: false,
          );
        } catch (_) {
          _skipNextPlayCount = false;
          rethrow;
        }
        if (_disposed || !_openGate.isCurrent(seq)) {
          _skipNextPlayCount = false;
          return;
        }
        _persistPaths(next);
        notifyListeners();
        return;
      }
      final current = currentPath;
      final start = next.indexOf(current).clamp(0, next.length - 1);
      await _reopenPreserving(
        paths: next,
        start: start,
        previousCurrent: current,
        wasPlaying: _player.state.playing,
        pos: _player.state.position,
        seq: seq,
      );
    });
  }

  Future<void> toggleShuffle() async {
    // 以持久化设置为准：打开新媒体后 media_kit 会重置实时 shuffle 状态，
    // 若读实时状态可能导致按钮状态与真实开关相反时点击无效。
    final next = !_settings.shuffle;
    try {
      await _player.setShuffle(next);
    } catch (_) {
      return;
    }
    if (_disposed) return;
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

  /// 从本地路径 / Android content:// URI 读取并导入 M3U 播放列表。
  ///
  /// 用于文件关联、拖拽与系统「打开方式」入口；读取失败给出明确提示。
  Future<int> importM3uSource(String source) async {
    final bytes = await IntentService.readUriBytes(source);
    if (bytes == null) {
      _notice(tr('无法读取 M3U 播放列表'));
      return 0;
    }
    final local = IntentService.localPathOf(source);
    String? baseDir;
    if (local != null) {
      final parent = File(local).parent;
      if (parent.path.isNotEmpty) baseDir = parent.path;
    }
    return importM3u(decodeM3uBytes(bytes), baseDir: baseDir);
  }
}
