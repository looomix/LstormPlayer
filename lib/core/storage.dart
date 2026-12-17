import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// 本地持久化层：基于 [SharedPreferences] 的版本化 JSON 存储。
///
/// 设计要点：
/// - 带 `sp.schema` 版本标记，老版本（v1，无 schema 键）数据自动读写兼容并升级；
/// - 全部读写都做了容错：损坏或旧版本的数据会退回到默认值，不会让 App 崩溃；
/// - 即使 SharedPreferences 初始化失败，也会退化为纯内存模式继续运行。
class AppStorage {
  AppStorage(this._prefs);

  static const int schemaVersion = 2;
  static const _kSchema = 'sp.schema';

  static const _kSettings = 'sp.settings.v1';
  static const _kResume = 'sp.resume.v1';
  static const _kPlaylist = 'sp.playlist.v1';
  static const _kFolders = 'sp.library.folders.v1';
  static const _kFavorites = 'sp.library.favorites.v1';
  static const _kRecent = 'sp.library.recent.v1';
  static const _kBookmarks = 'sp.bookmarks.v1';
  static const _kTrackMemory = 'sp.tracks.v1';
  static const _kStats = 'sp.stats.v1';
  static const _kWindow = 'sp.window.v1';

  final SharedPreferences? _prefs;

  static Future<AppStorage> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storage = AppStorage(prefs);
      await storage._migrate();
      return storage;
    } catch (_) {
      return AppStorage(null);
    }
  }

  /// 从 v1 升级到 v2：v1 只有基础键，新键缺失时读取默认值即可，
  /// 这里仅写入 schema 版本标记，保证后续迁移可追踪。
  Future<void> _migrate() async {
    final current = _prefs?.getInt(_kSchema) ?? 1;
    if (current >= schemaVersion) return;
    await _prefs?.setInt(_kSchema, schemaVersion);
  }

  String? _getString(String key) => _prefs?.getString(key);

  Future<void> _setString(String key, String value) async {
    try {
      await _prefs?.setString(key, value);
    } catch (_) {
      // 写入失败（磁盘满 / 权限）不影响正在进行的播放。
    }
  }

  Map<String, dynamic>? _readMap(String key) {
    final raw = _getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  List<String> _readStringList(String key) {
    final raw = _getString(key);
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <String>[];
      return decoded.whereType<String>().toList();
    } catch (_) {
      return <String>[];
    }
  }

  Future<void> _writeJson(String key, Object value) =>
      _setString(key, jsonEncode(value));

  // ---------------------------------------------------------------------------
  // 设置
  // ---------------------------------------------------------------------------

  AppSettings readSettings() {
    final map = _readMap(_kSettings);
    if (map == null) return const AppSettings();
    try {
      return AppSettings.fromJson(map);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> writeSettings(AppSettings settings) =>
      _writeJson(_kSettings, settings.toJson());

  // ---------------------------------------------------------------------------
  // 续播记录
  // ---------------------------------------------------------------------------

  Map<String, ResumeEntry> readResume() {
    final map = _readMap(_kResume);
    if (map == null) return <String, ResumeEntry>{};
    final result = <String, ResumeEntry>{};
    map.forEach((path, value) {
      if (value is Map) {
        final entry = ResumeEntry.fromJson(Map<String, dynamic>.from(value));
        if (entry.positionMs > 0) result[path] = entry;
      }
    });
    return result;
  }

  Future<void> writeResume(Map<String, ResumeEntry> entries) async {
    // 只保留最近更新的 500 条，避免无限增长。
    final sorted = entries.entries.toList()
      ..sort((a, b) => b.value.updatedAt.compareTo(a.value.updatedAt));
    final trimmed = <String, dynamic>{};
    for (final e in sorted.take(500)) {
      trimmed[e.key] = e.value.toJson();
    }
    await _writeJson(_kResume, trimmed);
  }

  // ---------------------------------------------------------------------------
  // 播放列表 / 媒体库
  // ---------------------------------------------------------------------------

  List<String> readPlaylist() => _readStringList(_kPlaylist);

  Future<void> writePlaylist(List<String> paths) =>
      _writeJson(_kPlaylist, paths);

  List<String> readFolders() => _readStringList(_kFolders);

  Future<void> writeFolders(List<String> folders) =>
      _writeJson(_kFolders, folders);

  List<String> readFavorites() => _readStringList(_kFavorites);

  Future<void> writeFavorites(List<String> favorites) =>
      _writeJson(_kFavorites, favorites);

  List<String> readRecent() => _readStringList(_kRecent);

  Future<void> writeRecent(List<String> recent) =>
      _writeJson(_kRecent, recent);

  // ---------------------------------------------------------------------------
  // 书签（按媒体路径索引）
  // ---------------------------------------------------------------------------

  Map<String, List<Bookmark>> readBookmarks() {
    final map = _readMap(_kBookmarks);
    if (map == null) return <String, List<Bookmark>>{};
    final result = <String, List<Bookmark>>{};
    map.forEach((path, value) {
      if (value is List) {
        final list = <Bookmark>[];
        for (final item in value) {
          if (item is Map) {
            list.add(Bookmark.fromJson(Map<String, dynamic>.from(item)));
          }
        }
        if (list.isNotEmpty) result[path] = list;
      }
    });
    return result;
  }

  Future<void> writeBookmarks(Map<String, List<Bookmark>> bookmarks) async {
    final out = <String, dynamic>{};
    bookmarks.forEach((path, list) {
      if (list.isNotEmpty) {
        out[path] = list.map((b) => b.toJson()).toList();
      }
    });
    await _writeJson(_kBookmarks, out);
  }

  // ---------------------------------------------------------------------------
  // 音轨 / 字幕轨道记忆（按媒体路径索引）
  // ---------------------------------------------------------------------------

  Map<String, TrackMemory> readTrackMemory() {
    final map = _readMap(_kTrackMemory);
    if (map == null) return <String, TrackMemory>{};
    final result = <String, TrackMemory>{};
    map.forEach((path, value) {
      if (value is Map) {
        result[path] = TrackMemory.fromJson(Map<String, dynamic>.from(value));
      }
    });
    return result;
  }

  Future<void> writeTrackMemory(Map<String, TrackMemory> memory) async {
    final out = <String, dynamic>{};
    final entries = memory.entries.toList();
    // 仅保留最近 300 条（Map 插入顺序近似最近使用顺序，超出时丢弃最早的）。
    final kept = entries.length > 300
        ? entries.sublist(entries.length - 300)
        : entries;
    for (final e in kept) {
      out[e.key] = e.value.toJson();
    }
    await _writeJson(_kTrackMemory, out);
  }

  // ---------------------------------------------------------------------------
  // 播放统计
  // ---------------------------------------------------------------------------

  Map<String, PlayStat> readStats() {
    final map = _readMap(_kStats);
    if (map == null) return <String, PlayStat>{};
    final result = <String, PlayStat>{};
    map.forEach((path, value) {
      if (value is Map) {
        result[path] = PlayStat.fromJson(Map<String, dynamic>.from(value));
      }
    });
    return result;
  }

  Future<void> writeStats(Map<String, PlayStat> stats) async {
    final sorted = stats.entries.toList()
      ..sort((a, b) => b.value.lastPlayedAt.compareTo(a.value.lastPlayedAt));
    final out = <String, dynamic>{};
    for (final e in sorted.take(1000)) {
      out[e.key] = e.value.toJson();
    }
    await _writeJson(_kStats, out);
  }

  // ---------------------------------------------------------------------------
  // 窗口状态（桌面端）
  // ---------------------------------------------------------------------------

  WindowBounds? readWindowBounds() {
    final map = _readMap(_kWindow);
    if (map == null) return null;
    try {
      final b = WindowBounds.fromJson(map);
      if (b.width < 320 || b.height < 96) return null;
      return b;
    } catch (_) {
      return null;
    }
  }

  Future<void> writeWindowBounds(WindowBounds bounds) =>
      _writeJson(_kWindow, bounds.toJson());
}