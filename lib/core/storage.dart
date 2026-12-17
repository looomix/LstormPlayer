import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// 本地持久化层：基于 [SharedPreferences] 的 JSON 键值存储。
///
/// 全部读写都做了容错：损坏或旧版本的数据会退回到默认值，不会让 App 崩溃；
/// 即使 SharedPreferences 初始化失败，也会退化为纯内存模式继续运行。
class AppStorage {
  AppStorage(this._prefs);

  static const _kSettings = 'sp.settings.v1';
  static const _kResume = 'sp.resume.v1';
  static const _kPlaylist = 'sp.playlist.v1';
  static const _kFolders = 'sp.library.folders.v1';
  static const _kFavorites = 'sp.library.favorites.v1';
  static const _kRecent = 'sp.library.recent.v1';

  final SharedPreferences? _prefs;

  static Future<AppStorage> load() async {
    try {
      return AppStorage(await SharedPreferences.getInstance());
    } catch (_) {
      return AppStorage(null);
    }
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
}