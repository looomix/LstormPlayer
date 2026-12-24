import 'dart:io';

import 'media_formats.dart';
import 'media_scanner.dart';

/// 拖拽文件解析结果：媒体文件 / 字幕文件 / 不支持而被忽略的数量。
class DroppedPaths {
  const DroppedPaths({
    required this.media,
    required this.subtitles,
    required this.ignored,
  });

  final List<String> media;
  final List<String> subtitles;
  final int ignored;

  bool get isEmpty => media.isEmpty && subtitles.isEmpty;
}

/// 把桌面端拖入的路径整理成媒体列表与字幕列表。
///
/// - 文件夹递归扫描为媒体文件列表；
/// - 媒体文件直接收录；
/// - 字幕文件单独收集（供调用方在媒体就绪后再加载）；
/// - 其余类型计入 [DroppedPaths.ignored]，由调用方决定是否提示用户。
Future<DroppedPaths> resolveDroppedPaths(List<String> paths) async {
  final media = <String>[];
  final subtitles = <String>[];
  var ignored = 0;
  for (final path in paths) {
    try {
      if (Directory(path).existsSync()) {
        media.addAll(await scanMediaFolder(path));
      } else if (isMediaFile(path)) {
        media.add(path);
      } else if (isSubtitleFile(path)) {
        subtitles.add(path);
      } else {
        ignored++;
      }
    } catch (_) {
      ignored++;
    }
  }
  return DroppedPaths(media: media, subtitles: subtitles, ignored: ignored);
}