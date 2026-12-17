import 'dart:io';

import 'package:flutter/foundation.dart';

import 'media_formats.dart';

/// 递归扫描文件夹中的媒体文件。
///
/// - 最多向下 [maxDepth] 层，最多收集 [maxFiles] 个文件，避免超大目录卡死；
/// - 跳过以 `.` 开头的隐藏文件/目录与符号链接；
/// - 无法访问的目录直接跳过；
/// - 结果按路径排序，保证每次打开顺序一致。
Future<List<String>> scanMediaFolder(
  String root, {
  int maxDepth = 6,
  int maxFiles = 2000,
}) async {
  final found = <String>[];

  Future<void> walk(Directory dir, int depth) async {
    if (depth > maxDepth || found.length >= maxFiles) return;
    List<FileSystemEntity> entries;
    try {
      entries = await dir.list(followLinks: false).toList();
    } catch (_) {
      return;
    }
    for (final entity in entries) {
      if (found.length >= maxFiles) break;
      final name = displayNameOf(entity.path);
      if (name.startsWith('.')) continue;
      if (entity is Directory) {
        await walk(entity, depth + 1);
      } else if (entity is File && isMediaFile(entity.path)) {
        found.add(entity.path);
      }
    }
  }

  await walk(Directory(root), 0);
  found.sort();
  return found;
}

/// 在后台 isolate 中扫描文件夹，避免大目录阻塞 UI 线程（媒体库使用）。
Future<List<String>> scanMediaFolderInIsolate(String root) {
  return compute(_scanTask, root);
}

List<String> _scanTask(String root) {
  final found = <String>[];
  const maxDepth = 6;
  const maxFiles = 2000;

  void walk(Directory dir, int depth) {
    if (depth > maxDepth || found.length >= maxFiles) return;
    List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final entity in entries) {
      if (found.length >= maxFiles) break;
      final name = displayNameOf(entity.path);
      if (name.startsWith('.')) continue;
      if (entity is Directory) {
        walk(entity, depth + 1);
      } else if (entity is File && isMediaFile(entity.path)) {
        found.add(entity.path);
      }
    }
  }

  walk(Directory(root), 0);
  found.sort();
  return found;
}

/// 搜索并按排序模式整理媒体列表（纯函数，供媒体库与单元测试使用）。
List<String> filterAndSortMedia(
  List<String> files, {
  String query = '',
  String sortBy = 'name',
}) {
  final q = query.trim().toLowerCase();
  final list = q.isEmpty
      ? List<String>.of(files)
      : files.where((f) {
          return displayNameOf(f).toLowerCase().contains(q) ||
              f.toLowerCase().contains(q);
        }).toList();
  switch (sortBy) {
    case 'time':
      list.sort((a, b) {
        try {
          final ta = File(a).statSync().modified;
          final tb = File(b).statSync().modified;
          return tb.compareTo(ta);
        } catch (_) {
          return displayNameOf(a).toLowerCase().compareTo(
                displayNameOf(b).toLowerCase(),
              );
        }
      });
    case 'size':
      list.sort((a, b) {
        try {
          final sa = File(a).lengthSync();
          final sb = File(b).lengthSync();
          return sb.compareTo(sa);
        } catch (_) {
          return 0;
        }
      });
    case 'path':
      list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    default:
      list.sort((a, b) => displayNameOf(a).toLowerCase().compareTo(
            displayNameOf(b).toLowerCase(),
          ));
  }
  return list;
}