/// LRC 歌词解析与当前行定位（纯函数）。
library;

/// 一行歌词。
class LrcLine {
  const LrcLine({required this.ms, required this.text});

  final int ms;
  final String text;
}

final RegExp _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');

/// 解析 LRC 文本，按时间升序返回。支持一行多个时间标签与元数据标签（[ti:] 等被忽略）。
List<LrcLine> parseLrc(String content) {
  final lines = <LrcLine>[];
  for (final raw in content.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final matches = _timeTag.allMatches(line).toList();
    if (matches.isEmpty) continue;
    final text =
        line.replaceAll(_timeTag, '').trim();
    if (text.isEmpty) continue;
    for (final m in matches) {
      final min = int.parse(m.group(1)!);
      final sec = int.parse(m.group(2)!);
      final fracRaw = m.group(3);
      var frac = 0;
      if (fracRaw != null) {
        if (fracRaw.length == 1) {
          frac = int.parse(fracRaw) * 100;
        } else if (fracRaw.length == 2) {
          frac = int.parse(fracRaw) * 10;
        } else {
          frac = int.parse(fracRaw.substring(0, 3));
        }
      }
      lines.add(LrcLine(ms: min * 60000 + sec * 1000 + frac, text: text));
    }
  }
  lines.sort((a, b) => a.ms.compareTo(b.ms));
  return lines;
}

/// 返回 [positionMs] 对应的歌词行索引；没有命中返回 -1。
int lrcIndexAt(List<LrcLine> lines, int positionMs) {
  if (lines.isEmpty || positionMs < lines.first.ms) return -1;
  var lo = 0;
  var hi = lines.length - 1;
  var ans = 0;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (lines[mid].ms <= positionMs) {
      ans = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return ans;
}

/// 选择同目录下的歌词文件：优先同名 `.lrc`，其次 `<文件名>.lrc`。
String? pickLrcName(String mediaFileName, List<String> candidateNames) {
  final lower = mediaFileName.toLowerCase();
  final dot = lower.lastIndexOf('.');
  final base = dot <= 0 ? mediaFileName : mediaFileName.substring(0, dot);
  final exact = '$base.lrc'.toLowerCase();
  final full = '$lower.lrc';
  final candidates =
      candidateNames.where((n) => n.toLowerCase().endsWith('.lrc')).toList();
  for (final n in candidates) {
    if (n.toLowerCase() == exact) return n;
  }
  for (final n in candidates) {
    if (n.toLowerCase() == full) return n;
  }
  return null;
}