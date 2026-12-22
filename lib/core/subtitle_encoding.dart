/// 字幕编码探测（纯函数）。
///
/// 不做完整码表转换，而是探测常见编码并映射到 libmpv 的 `sub-codepage` 选项，
/// 由 libmpv 负责实际转码，避免在 Dart 侧引入庞大的编码表。
library;

/// 探测结果：编码名采用 libmpv `sub-codepage` 可识别的写法。
class EncodingDetection {
  const EncodingDetection({required this.encoding, required this.confidence});

  /// 例如 `utf-8`、`gb18030`、`big5`、`shift_jis`。
  final String encoding;

  /// 0..1，越高越确定。
  final double confidence;
}

/// 根据字节内容猜测字幕文本编码。
EncodingDetection detectSubtitleEncoding(List<int> bytes) {
  if (bytes.isEmpty) {
    return const EncodingDetection(encoding: 'utf-8', confidence: 0.2);
  }
  // 1. BOM 优先。
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return const EncodingDetection(encoding: 'utf-8', confidence: 1.0);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return const EncodingDetection(encoding: 'utf-16le', confidence: 1.0);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return const EncodingDetection(encoding: 'utf-16be', confidence: 1.0);
  }

  // 2. 严格 UTF-8 校验 + 统计非 ASCII 字节。
  var nonAscii = 0;
  var validUtf8 = true;
  var i = 0;
  while (i < bytes.length) {
    final b = bytes[i];
    if (b < 0x80) {
      i++;
      continue;
    }
    nonAscii++;
    int need;
    int min;
    if (b >= 0xC2 && b <= 0xDF) {
      need = 1;
      min = 0x80;
    } else if (b >= 0xE0 && b <= 0xEF) {
      need = 2;
      min = 0x800;
    } else if (b >= 0xF0 && b <= 0xF4) {
      need = 3;
      min = 0x10000;
    } else {
      validUtf8 = false;
      break;
    }
    if (i + need >= bytes.length) {
      validUtf8 = false;
      break;
    }
    var cp = b & (0xFF >> (need + 2));
    var ok = true;
    for (var k = 1; k <= need; k++) {
      final c = bytes[i + k];
      if ((c & 0xC0) != 0x80) {
        ok = false;
        break;
      }
      cp = (cp << 6) | (c & 0x3F);
    }
    if (!ok || cp < min || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) {
      validUtf8 = false;
      break;
    }
    i += need + 1;
  }
  if (validUtf8) {
    return EncodingDetection(
      encoding: 'utf-8',
      confidence: nonAscii == 0 ? 0.8 : 0.95,
    );
  }

  // 3. 非法 UTF-8 时，根据高频字节分布区分 GBK 家族 / Big5 / Shift_JIS。
  var gbHits = 0;
  var big5Hits = 0;
  var sjisHits = 0;
  for (var j = 0; j + 1 < bytes.length; j++) {
    final a = bytes[j];
    final b = bytes[j + 1];
    if (a >= 0x81 && a <= 0xFE && b >= 0x40 && b <= 0xFE && b != 0x7F) {
      if (a >= 0xB0 && a <= 0xF7 && b >= 0xA1 && b <= 0xFE) gbHits++;
      if (a >= 0xA4 && a <= 0xC6 && b >= 0x40 && b <= 0x7E) big5Hits++;
      if (a >= 0xA4 && a <= 0xA5 && b >= 0xA1 && b <= 0xF3) sjisHits++;
    }
  }
  if (sjisHits > gbHits && sjisHits > big5Hits && sjisHits > 0) {
    return const EncodingDetection(encoding: 'shift_jis', confidence: 0.6);
  }
  if (big5Hits > gbHits && big5Hits > 0) {
    return const EncodingDetection(encoding: 'big5', confidence: 0.65);
  }
  // 简体中文环境中 GBK/GB18030 最常见，统一交给 gb18030（兼容 GBK/GB2312）。
  return EncodingDetection(
    encoding: 'gb18030',
    confidence: gbHits > 0 ? 0.8 : 0.5,
  );
}

/// 截取用于编码探测的文件头部样本，避免在 UTF-8 多字节字符中间截断造成误判。
List<int> subtitleEncodingSample(List<int> bytes, {int maxBytes = 262144}) {
  if (bytes.length <= maxBytes) return bytes;
  var end = maxBytes;
  // 回退到当前 UTF-8 字符的起始字节；若该字符被截断则一并舍弃。
  var start = end - 1;
  while (start >= 0 && end - start < 4 && (bytes[start] & 0xC0) == 0x80) {
    start--;
  }
  if (start >= 0) {
    final lead = bytes[start];
    final need = lead >= 0xF0
        ? 4
        : (lead >= 0xE0 ? 3 : (lead >= 0xC0 ? 2 : 1));
    if (end - start < need) end = start;
  }
  return bytes.sublist(0, end);
}

/// 把 `sub-codepage` 属性值转换为可选编码列表中的 id。
String encodingToSetting(String detected) => switch (detected) {
      'utf-8' => 'utf-8',
      'gb18030' || 'gbk' || 'gb2312' => 'gb18030',
      'big5' => 'big5',
      'shift_jis' => 'shift_jis',
      'utf-16le' || 'utf-16be' => detected,
      _ => 'auto',
    };