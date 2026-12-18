/// 媒体格式注册表 —— 定义播放器识别与展示的音视频 / 字幕扩展名。
///
/// 以下格式由 libmpv / FFmpeg 原生支持解码与解封装，无需额外插件：
/// - 视频：MP4 / MKV / AVI / WMV / FLV / MOV / RMVB / RM / TS / M2TS / WEBM / VOB / MPG / 3GP ...
/// - 音频：MP3 / FLAC / APE / AAC / M4A / WAV / WMA / OGG / OPUS / AC3 / DTS ...
/// - 字幕：SRT / ASS / SSA / SUB / IDX / SUP / SMI / VTT（libass 渲染）
library;

const Set<String> kVideoExtensions = {
  'mp4', 'm4v', 'mkv', 'webm', 'avi', 'wmv', 'asf', 'flv', 'f4v', 'mov', 'qt',
  'rm', 'rmvb', 'ts', 'm2ts', 'mts', 'tp', 'trp', 'mpg', 'mpeg', 'mpe', 'vob',
  'dat', '3gp', '3g2', 'ogv', 'ogm', 'divx', 'hevc', '265', 'vp9', 'pmp',
};

const Set<String> kAudioExtensions = {
  'mp3', 'flac', 'ape', 'aac', 'm4a', 'wav', 'wma', 'ogg', 'oga', 'opus',
  'ac3', 'dts', 'mka', 'tta', 'tak', 'aiff', 'aif', 'amr', 'mid', 'midi',
  'm4b', 'm4p', 'ra', 'au',
};

const Set<String> kSubtitleExtensions = {
  'srt', 'ass', 'ssa', 'sub', 'idx', 'sup', 'smi', 'vtt',
};

/// 取小写扩展名（不含点）；没有扩展名返回空串。
///
/// 同时兼容 Windows 反斜杠与 POSIX 斜杠路径；以点开头的隐藏文件（如 `.hidden`）视为无扩展名。
String extensionOf(String path) {
  final name = displayNameOf(path);
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}

bool isMediaFile(String path) {
  final ext = extensionOf(path);
  return kVideoExtensions.contains(ext) || kAudioExtensions.contains(ext);
}

bool isSubtitleFile(String path) => kSubtitleExtensions.contains(extensionOf(path));

/// 取路径最后一段作为显示名，兼容 `/` 与 `\`。
///
/// Android `content://` URI 会先做百分号解码并取 `document/` 之后的文件名
/// （例如 `content://.../document/primary%3AMovies%2Ffoo.mkv` → `foo.mkv`）。
String displayNameOf(String path) {
  var normalized = path;
  if (normalized.startsWith('content://')) {
    var decoded = normalized;
    try {
      decoded = Uri.decodeFull(normalized);
    } catch (_) {}
    // 去掉查询参数后取最后一段；部分 provider 的路径里仍带 `/`。
    final q = decoded.indexOf('?');
    if (q >= 0) decoded = decoded.substring(0, q);
    final tail = decoded.substring(decoded.lastIndexOf('/') + 1);
    final lastColon = tail.lastIndexOf(':');
    final cleaned = lastColon >= 0 ? tail.substring(lastColon + 1) : tail;
    final slash = cleaned.lastIndexOf('/');
    return slash >= 0 ? cleaned.substring(slash + 1) : cleaned;
  }
  normalized = path.replaceAll('\\', '/');
  final idx = normalized.lastIndexOf('/');
  return idx < 0 ? normalized : normalized.substring(idx + 1);
}