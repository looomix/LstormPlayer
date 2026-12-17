/// 章节解析：读取 libmpv `chapter-list` 属性返回的 JSON 文本。
library;

import 'dart:convert';

class Chapter {
  const Chapter({required this.title, required this.startMs});

  final String title;
  final int startMs;

  String get label => title.trim().isEmpty ? '未命名章节' : title.trim();
}

/// 解析 `[{"title":"...","time":12.5}, ...]`，按开始时间升序，忽略异常项。
List<Chapter> parseChapters(String? rawJson) {
  if (rawJson == null || rawJson.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List) return const [];
    final out = <Chapter>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final title = item['title']?.toString() ?? '';
      final time = item['time'];
      if (time is! num) continue;
      out.add(Chapter(title: title, startMs: (time * 1000).round()));
    }
    out.sort((a, b) => a.startMs.compareTo(b.startMs));
    return out;
  } catch (_) {
    return const [];
  }
}

/// 返回当前位置所属章节索引；没有章节返回 -1。
int chapterIndexAt(List<Chapter> chapters, int positionMs) {
  if (chapters.isEmpty || positionMs < chapters.first.startMs) return -1;
  var idx = 0;
  for (var i = 0; i < chapters.length; i++) {
    if (chapters[i].startMs <= positionMs) {
      idx = i;
    } else {
      break;
    }
  }
  return idx;
}