/// mpv.conf / input.conf 兼容导入（纯函数，便于单测）。
///
/// 设计目标：让用户把熟悉的 mpv 配置片段带进 LstormPlayer，同时守住应用边界：
/// - 只解析 `key=value`（mpv.conf）与 `key command`（input.conf）两类行；
/// - 仅放行一份**白名单**属性，避免用户配置破坏 UI 接管的关键项（vo / hwdec 等）
///   或引入网络访问（如 `stream-open-duration`、`http-*`）；
/// - 忽略注释（`#`）、空行与非法行，返回结构化的解析结果供 UI 展示与确认。
library;

import 'dart:convert';

/// 一条被识别的 mpv.conf 配置项。
class MpvConfEntry {
  const MpvConfEntry({required this.key, required this.value, this.line = 0});

  final String key;
  final String value;
  final int line;

  @override
  String toString() => '$key=$value';
}

/// 允许通过 mpv.conf 导入的属性白名单。
///
/// 仅包含不改变产品定位（纯本地/无网络）、且 UI 能正确展示结果的属性。
/// 涉及输出驱动（vo/ao）、硬解（hwdec）、脚本与网络的属性一律拒绝。
const Set<String> kMpvConfAllowedKeys = {
  'volume',
  'sub-font-size',
  'sub-color',
  'sub-border-size',
  'sub-shadow-offset',
  'sub-back-color',
  'sub-delay',
  'sub-scale',
  'sub-ass-force-style',
  'audio-delay',
  'speed',
  'brightness',
  'contrast',
  'saturation',
  'gamma',
  'hue',
  'deinterlace',
  'tone-mapping',
  'target-colorspace-hint',
  'video-aspect-override',
  'video-rotate',
  'video-zoom',
  'video-unscaled',
  'hwdec-codecs',
  'audio-channels',
  'video-sync',
  'interpolation',
  'keep-open',
  'osd-level',
};

/// 解析结果：放行项 + 被拒绝项（含原因）。
class MpvConfResult {
  const MpvConfResult({
    required this.accepted,
    required this.rejectedKeys,
    required this.blockedLines,
  });

  final List<MpvConfEntry> accepted;
  final Set<String> rejectedKeys;
  final int blockedLines;
}

/// 解析 mpv.conf 文本。
///
/// - `key = value` 或 `key value` 均视为配置项（兼容 input.conf 写法）；
/// - `#` 开头为注释；行内 `#` 之后的内容忽略；
/// - 白名单外的键记入 [MpvConfResult.rejectedKeys]，不计入 accepted；
/// - 空值 / 空键 / 明显非法行计入 [MpvConfResult.blockedLines]。
MpvConfResult parseMpvConf(String text, {Set<String>? allowedKeys}) {
  final allowed = allowedKeys ?? kMpvConfAllowedKeys;
  final accepted = <MpvConfEntry>[];
  final rejected = <String>{};
  var blocked = 0;

  final lines = const LineSplitter().convert(text);
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    // 去掉行内注释：只有位于空白之后的 `#` 才算注释，避免把颜色值
    // （如 `sub-color=#FF0000`）误当成注释截断。
    final comment = RegExp(r'\s#').firstMatch(line);
    if (comment != null) line = line.substring(0, comment.start).trim();
    if (line.isEmpty) continue;

    String key;
    String value;
    final eq = line.indexOf('=');
    if (eq > 0) {
      key = line.substring(0, eq).trim();
      value = line.substring(eq + 1).trim();
    } else {
      final sp = RegExp(r'\s+').firstMatch(line);
      if (sp == null) {
        blocked++;
        continue;
      }
      key = line.substring(0, sp.start).trim();
      value = line.substring(sp.end).trim();
    }

    if (key.isEmpty || value.isEmpty || key.contains(RegExp(r'\s'))) {
      blocked++;
      continue;
    }
    if (!allowed.contains(key)) {
      rejected.add(key);
      continue;
    }
    accepted.add(MpvConfEntry(key: key, value: value, line: i + 1));
  }

  return MpvConfResult(
    accepted: accepted,
    rejectedKeys: rejected,
    blockedLines: blocked,
  );
}

/// 将解析出的配置项去重（同键取最后一次），用于实际下发。
Map<String, String> collapseMpvConf(Iterable<MpvConfEntry> entries) {
  final out = <String, String>{};
  for (final e in entries) {
    out[e.key] = e.value;
  }
  return out;
}
