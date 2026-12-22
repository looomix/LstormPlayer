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
      if (_displayNames.length > 600) {
        final keep = need.where(_displayNames.containsKey).toList();
        final kept = <String, String>{
          for (final p in keep) p: _displayNames[p]!,
        };
        _displayNames
          ..clear()
          ..addAll(kept);
      }
      if (changed && !_disposed) notifyListeners();
    } catch (_) {
      // 平台查询失败（权限撤销 / provider 异常）时保持回退名称，不产生未捕获异步异常。
    } finally {
      _namePending.removeAll(need);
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
    _lastMediaPath = '';
    final list = valid.map(_mediaOf).toList();
    try {
      await _enqueueOpen(() async {
        if (_disposed || !_openGate.isCurrent(seq)) return;
        await _player.open(Playlist(list, index: start), play: true);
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
      if (index == currentIndex) _resume.remove(path);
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
    _failedPaths.clear();
  }

  Future<void> _clearPlaylistInternal() async {
    _skipTimer?.cancel();
    _skipTimer = null;
    await _player.stop();
    final len = medias.length;
    for (var i = len - 1; i >= 0; i--) {
      await _player.remove(i);
    }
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
      // media_kit 的 move(from, to) 语义：把 from 移到 to 的位置。
      await _player.move(from, to);
      _persistPlaylist();
      notifyListeners();
    });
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
      final wasPlaying = _player.state.playing;
      final pos = _player.state.position;
      await _player.open(
        Playlist(sorted.map(_mediaOf).toList(), index: start),
        play: wasPlaying,
      );
      if (_disposed || !_openGate.isCurrent(seq)) return;
      if (pos > const Duration(seconds: 1)) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (_disposed || !_openGate.isCurrent(seq)) return;
        await _player.seek(pos);
      }
      if (_disposed || !_openGate.isCurrent(seq)) return;
      _persistPaths(sorted);
      notifyListeners();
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
      final wasPlaying = _player.state.playing;
      await _player.open(
        Playlist(unique.map(_mediaOf).toList(), index: start),
        play: wasPlaying,
      );
      if (_disposed || !_openGate.isCurrent(seq)) return;
      _persistPaths(unique);
      notifyListeners();
      _notice(trArgs('已移除 {0} 个重复项', [removed]));
    });
  }

  /// 移除失效的本地文件（`content://` 等虚拟 URI 不在此处判定失效）。
  Future<void> removeMissingFromPlaylist() async {
    await _enqueueOpen(() async {
      if (_disposed) return;
      final before = medias.map(uriOf).toList();
      final kept = removeMissingFiles(before, (p) => File(p).existsSync());
      if (kept.length == before.length) {
        _notice(tr('播放列表中没有失效文件'));
        return;
      }
      final seq = _openGate.begin();
      final removed = before.length - kept.length;
      final current = currentPath;
      if (kept.isEmpty) {
        await _clearPlaylistInternal();
        _notice(trArgs('已移除 {0} 个失效文件，播放列表已清空', [removed]));
        return;
      }
      final start = kept.contains(current) ? kept.indexOf(current) : 0;
      final wasPlaying = _player.state.playing;
      await _player.open(
        Playlist(kept.map(_mediaOf).toList(), index: start),
        play: wasPlaying,
      );
      if (_disposed || !_openGate.isCurrent(seq)) return;
      _persistPaths(kept);
      notifyListeners();
      _notice(trArgs('已移除 {0} 个失效文件', [removed]));
    });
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
}
