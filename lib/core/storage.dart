import 'dart:async';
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
  static const _kCurrentPath = 'sp.playlist.current.v1';
  static const _kFolders = 'sp.library.folders.v1';
  static const _kFavorites = 'sp.library.favorites.v1';
  static const _kRecent = 'sp.library.recent.v1';
  static const _kBookmarks = 'sp.bookmarks.v1';
  static const _kTrackMemory = 'sp.tracks.v1';
  static const _kStats = 'sp.stats.v1';
  static const _kWindow = 'sp.window.v1';

  final SharedPreferences? _prefs;

  /// 去抖队列：合并高频写入（进度 / 统计 / 设置），退出或切后台时用 [flush] 强制落盘。
  final Map<String, String> _pending = <String, String>{};
  final Map<String, Timer> _timers = <String, Timer>{};
  /// [SharedPreferences] 不可用时的纯内存回退，保证本次会话内读写仍然一致。
  final Map<String, String> _memory = <String, String>{};
  final Set<String> _backedUpCorrupt = <String>{};
  static const Duration writeDebounce = Duration(milliseconds: 350);

  /// 当前是否有尚未落盘的写入（供诊断与测试使用）。
  bool get hasPendingWrites => _pending.isNotEmpty;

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

  String? _getString(String key) =>
      _pending[key] ?? _prefs?.getString(key) ?? _memory[key];

  /// 去抖写入：同一键的连续写只保留最后一次，[_flushKey] 或 [flush] 时真正落盘。
  Future<void> _setString(String key, String value,
      {bool immediate = false}) async {
    if (_prefs == null) {
      _memory[key] = value;
      return;
    }
    _pending[key] = value;
    _timers.remove(key)?.cancel();
    if (immediate) return _flushKey(key);
    _timers[key] = Timer(writeDebounce, () => unawaited(_flushKey(key)));
  }

  Future<void> _flushKey(String key) async {
    _timers.remove(key)?.cancel();
    final value = _pending.remove(key);
    if (value == null) return;
    try {
      await _prefs?.setString(key, value);
    } catch (_) {
      // 写入失败（磁盘满 / 权限）不影响正在进行的播放。
    }
  }

  /// 立即把队列中的所有待写数据落盘（退出 / 切后台 / 关键设置变更时调用）。
  Future<void> flush() async {
    final keys = _pending.keys.toList();
    for (final key in keys) {
      await _flushKey(key);
    }
  }

  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    // 把尚未落盘的写入交给事件循环完成，避免销毁时静默丢失最后一次状态。
    for (final key in _pending.keys.toList()) {
      unawaited(_flushKey(key));
    }
  }

  /// 损坏的 JSON 原文另存到 `sp.corrupt.<key>`，便于事后排查，同时不阻塞读取回退默认值。
  void _backupCorrupt(String key, String raw) {
    if (!_backedUpCorrupt.add(key)) return;
    try {
      final future = _prefs?.setString('sp.corrupt.$key', raw);
      if (future != null) unawaited(future.catchError((_) => false));
    } catch (_) {}
  }

  T? _decodeOrBackup<T>(String key, T? Function(Object? decoded) parse) {
    final raw = _getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return parse(jsonDecode(raw));
    } catch (_) {
      _backupCorrupt(key, raw);
      return null;
    }
  }

  Map<String, dynamic>? _readMap(String key) {
    return _decodeOrBackup<Map<String, dynamic>>(key, (decoded) {
      return decoded is Map<String, dynamic> ? decoded : null;
    });
  }

  List<String> _readStringList(String key) {
    final parsed = _decodeOrBackup<List<String>>(key, (decoded) {
      if (decoded is! List) return <String>[];
      return decoded
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    });
    return parsed ?? <String>[];
  }

  Future<void> _writeJson(String key, Object value, {bool immediate = false}) =>
      _setString(key, jsonEncode(value), immediate: immediate);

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
      if (value is Map && path.isNotEmpty) {
        try {
          final entry = ResumeEntry.fromJson(Map<String, dynamic>.from(value));
          if (entry.positionMs > 0 && entry.durationMs >= 0) {
            result[path] = entry;
          }
        } catch (_) {}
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

  /// 上次正在播放的媒体路径（用于启动时定位回上次播放项）。
  String readCurrentPath() => (_getString(_kCurrentPath) ?? '').trim();

  Future<void> writeCurrentPath(String path) =>
      _setString(_kCurrentPath, path);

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
            try {
              list.add(Bookmark.fromJson(Map<String, dynamic>.from(item)));
            } catch (_) {}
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
      if (value is Map && path.isNotEmpty) {
        try {
          result[path] = TrackMemory.fromJson(Map<String, dynamic>.from(value));
        } catch (_) {}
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
      if (value is Map && path.isNotEmpty) {
        try {
          result[path] = PlayStat.fromJson(Map<String, dynamic>.from(value));
        } catch (_) {}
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