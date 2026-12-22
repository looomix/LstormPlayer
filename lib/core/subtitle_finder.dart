import 'dart:io';

import 'media_formats.dart';

/// 同名字幕自动匹配（同目录、同文件名）。
///
/// 匹配规则（分数从高到低）：
/// 1. 与视频完全同名：`movie.mkv` → `movie.srt`
/// 2. 带语言后缀：`movie.zh.srt`、`movie_chs.ass`、`movie.zh-CN.srt`、`movie[zh].srt`
/// 3. 语言后缀为中文/双语时优先；同分时按 ASS/SSA > SRT > 其他 排序
class SubtitleFinder {
  const SubtitleFinder._();

  /// 中文与双语语言标记（小写比较）。
  static const Set<String> preferredTags = {
    'zh', 'chs', 'chi', 'sc', 'cn', 'zh-cn', 'zh-hans', 'zh-hant', 'cht',
    'tc', 'tw', 'hk', 'gb', 'big5', 'chs&eng', 'zh&en', 'chs_eng', '中',
    '中文', '简体', '繁体', '双语',
  };

  /// 在 [mediaPath] 所在目录中寻找最合适的同名字幕文件，找不到返回 null。
  static Future<String?> find(String mediaPath) async {
    final sep = Platform.pathSeparator;
    final normalized = mediaPath.replaceAll('\\', sep).replaceAll('/', sep);
    final slash = normalized.lastIndexOf(sep);
    if (slash <= 0) return null;
    final dirPath = normalized.substring(0, slash);
    final fileName = normalized.substring(slash + 1);

    List<FileSystemEntity> entries;
    try {
      entries = await Directory(dirPath).list(followLinks: false).toList();
    } catch (_) {
      return null; // 目录不可读（权限 / 已移除）
    }

    final names = <String>[];
    for (final e in entries) {
      if (e is File) {
        names.add(displayNameOf(e.path));
      }
    }
    final best = pickBest(fileName, names);
    if (best == null) return null;
    return '$dirPath$sep$best';
  }

  /// 纯函数版本：从 [candidateNames]（同目录下的文件名）里为 [mediaFileName] 选出最佳字幕文件名。
  static String? pickBest(String mediaFileName, List<String> candidateNames) {
    final dot = mediaFileName.lastIndexOf('.');
    final base = dot <= 0 ? mediaFileName : mediaFileName.substring(0, dot);
    if (base.isEmpty) return null;
    final baseLower = base.toLowerCase();

    String? bestName;
    var bestScore = -1;

    for (final name in candidateNames) {
      if (!isSubtitleFile(name)) continue;
      final nameLower = name.toLowerCase();
      if (!nameLower.startsWith(baseLower)) continue;

      final rest = nameLower.substring(baseLower.length);
      if (rest.isEmpty) continue;
      // 必须以分隔符开头或直接是扩展名，避免 movie 匹配到 movie2.srt。
      final isExact =
          rest.startsWith('.') && rest.indexOf('.', 1) == -1;
      final tag = isExact ? null : _extractTag(rest);
      if (!isExact && tag == null) continue;

      var score = 0;
      if (isExact) {
        score += 1000;
      } else {
        score += 600;
        final tagText = tag!;
        if (preferredTags.contains(tagText)) score += 200;
        // 双语标记（同时包含中英）额外加分。
        if (tagText.contains('&') ||
            tagText.contains('+') ||
            tagText.contains('_')) {
          score += 50;
        }
      }
      score += _formatBonus(nameLower);
      // 分数相同时取文件名更短的，结果更稳定。
      if (score > bestScore ||
          (score == bestScore &&
              bestName != null &&
              name.length < bestName.length)) {
        bestScore = score;
        bestName = name;
      }
    }
    return bestName;
  }

  /// 从 `rest`（base 之后的部分）提取语言/版本标记。
  ///
  /// 支持 `.zh-CN.srt`、`_chs.ass`、`-zh.srt`、`[zh].srt`、`(zh).srt` 等写法，
  /// 返回规范化后的标记（例如 `.zh-CN.srt` → `zh-cn`、`[zh].srt` → `zh`）。
  static String? _extractTag(String rest) {
    final lastDot = rest.lastIndexOf('.');
    if (lastDot <= 0) return null;
    var middle = rest.substring(0, lastDot);
    if (middle.isEmpty) return null;
    // 仅接受分隔符 / 方括号 / 圆括号 / 空白开头的后缀，拒绝 movie2.srt。
    if (!'._-[(（【 \t'.contains(middle[0])) return null;
    // 去掉括号与空白，但保留 `_`、`&`、`+` 等双语连接符。
    middle = middle.replaceAll(RegExp(r'[\[\]\(\)（）【】\s]'), '');
    middle = middle.replaceAll(RegExp(r'^[._-]+|[._-]+$'), '');
    return middle.isEmpty ? null : middle;
  }

  static int _formatBonus(String lowerName) {
    if (lowerName.endsWith('.ass')) return 30;
    if (lowerName.endsWith('.ssa')) return 25;
    if (lowerName.endsWith('.srt')) return 20;
    if (lowerName.endsWith('.vtt')) return 15;
    if (lowerName.endsWith('.smi')) return 10;
    return 0;
  }
}