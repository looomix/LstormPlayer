part of 'player_controller.dart';

// 由 player_controller.dart 拆分：章节 / 书签 / 媒体库文件夹与收藏

extension LibraryOps on PlayerController {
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
    // 正在播放的媒体不再被定时保存立刻写回，直到切到别的媒体或重新打开列表。
    _resumeMutedPath = currentPath;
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
  ///
  /// 仅记录文件名而非完整路径；错误文案里若夹带当前路径也替换为文件名，
  /// 避免导出的诊断文本泄露本机用户名等目录信息。
  String diagnosticsText(String appVersion) {
    final path = currentPath;
    var error = _error;
    if (error != null && path.isNotEmpty) {
      error = error.replaceAll(path, displayNameOf(path));
    }
    return buildDiagnostics(
      settings: _settings,
      appVersion: appVersion,
      engine: engineDescription,
      mediaCount: medias.length,
      resumeCount: _resume.length,
      favoriteCount: _favorites.length,
      libraryFolderCount: _folders.length,
      bookmarkCount: bookmarkCount,
      currentMedia: path.isEmpty ? null : displayNameOf(path),
      currentError: error,
    );
  }
}
