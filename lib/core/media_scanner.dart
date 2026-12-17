import 'dart:io';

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