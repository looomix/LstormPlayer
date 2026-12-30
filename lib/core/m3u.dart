/// M3U / M3U8 播放列表解析与导出（纯函数，便于单测）。
library;

import 'dart:convert';
import 'dart:io';

import 'media_formats.dart';

/// 解析结果：条目路径 + 保留的标题信息（仅用于导出时写 #EXTINF）。
class M3uEntry {
  const M3uEntry({required this.path, this.title});

  final String path;
  final String? title;
}

/// 判断一行是否为可忽略的 M3U 元信息。
bool _isDirective(String line) {
  final l = line.trimLeft();
  return l.isEmpty || l.startsWith('#');
}

/// 解析 M3U 文本。支持 `#EXTINF:时长,标题`、绝对路径、`file://` URI、相对路径（相对 [baseDir]）。
List<M3uEntry> parseM3u(String content, {String? baseDir}) {
  final out = <M3uEntry>[];
  final seen = <String>{};
  String? pendingTitle;
  final lines = const LineSplitter().convert(content);
  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF:')) {
      final comma = line.indexOf(',');
      pendingTitle = comma >= 0 && comma + 1 < line.length
          ? line.substring(comma + 1).trim()
          : null;
      continue;
    }
    if (_isDirective(line)) continue;
    var path = line;
    if (path.startsWith('file://')) {
      try {
        path = Uri.parse(path).toFilePath();
      } catch (_) {
        continue;
      }
    } else if (!path.contains('://') && !_isAbsolute(path) && baseDir != null) {
      final sep = Platform.pathSeparator;
      path = path.startsWith(sep)
          ? path
          : '$baseDir$sep${path.replaceAll('/', sep)}';
    }
    if (path.isEmpty || seen.contains(path)) {
      pendingTitle = null;
      continue;
    }
    seen.add(path);
    out.add(M3uEntry(path: path, title: pendingTitle));
    pendingTitle = null;
  }
  return out;
}

bool _isAbsolute(String path) {
  // POSIX 绝对路径与 UNC 网络路径（\\server\share 或 //server/share）。
  if (path.startsWith('/') || path.startsWith(r'\\')) return true;
  // Windows 盘符路径：C:\ 或 C:/
  return path.length >= 3 &&
      RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(path.substring(0, 3));
}

/// 导出 M3U 文本。文件路径统一输出为 `file://` URI（含中文安全转义）。
String buildM3u(List<String> paths, {String Function(String path)? nameOf}) {
  final sb = StringBuffer('#EXTM3U\n');
  for (final path in paths) {
    if (path.isEmpty) continue;
    final rawName = nameOf?.call(path) ?? displayNameOf(path);
    // 标题中的换行会破坏 M3U 行结构，统一替换为空格。
    final name = rawName.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    sb.write('#EXTINF:-1,$name\n');
    if (path.contains('://')) {
      sb.write('$path\n');
    } else {
      sb.write('${Uri.file(path)}\n');
    }
  }
  return sb.toString();
}

/// 从字节解析 M3U（自动识别 BOM 的 UTF-8 与 UTF-16LE/BE BOM）。
String decodeM3uBytes(List<int> bytes) {
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes.sublist(2), littleEndian: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes.sublist(2), littleEndian: false);
  }
  final body = (bytes.length >= 3 &&
          bytes[0] == 0xEF &&
          bytes[1] == 0xBB &&
          bytes[2] == 0xBF)
      ? bytes.sublist(3)
      : bytes;
  return utf8.decode(body, allowMalformed: true);
}

String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
  final units = <int>[];
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    final a = bytes[i];
    final b = bytes[i + 1];
    units.add(littleEndian ? (a | (b << 8)) : ((a << 8) | b));
  }
  return String.fromCharCodes(units);
}

/// 清理播放列表中失效的本地文件（`content://` 等虚拟 URI 保留，`file://` 按本地文件校验）。
List<String> removeMissingFiles(
    List<String> paths, bool Function(String) exists) {
  return paths.where((p) {
    if (p.trim().isEmpty) return false;
    if (p.contains('://') && !p.startsWith('file://')) return true;
    return exists(p);
  }).toList();
}

/// 去重并保持首次出现顺序。
List<String> dedupePaths(List<String> paths) {
  final seen = <String>{};
  final out = <String>[];
  for (final p in paths) {
    final t = p.trim();
    if (t.isEmpty) continue;
    if (seen.add(t)) out.add(t);
  }
  return out;
}

/// 排序模式：文件名 / 路径 / 长度（仅本地文件有效）。
enum PlaylistSort { name, path, none }

List<String> sortPaths(List<String> paths, PlaylistSort mode) {
  final copy = List<String>.of(paths);
  switch (mode) {
    case PlaylistSort.none:
      break;
    case PlaylistSort.name:
      copy.sort(
        (a, b) => displayNameOf(a).toLowerCase().compareTo(
              displayNameOf(b).toLowerCase(),
            ),
      );
    case PlaylistSort.path:
      copy.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }
  return copy;
}

/// 判断路径是否为 Android 内容 URI。
bool isContentUri(String path) => path.startsWith('content://');
