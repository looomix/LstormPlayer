/// 媒体格式注册表 —— 定义播放器识别与展示的音视频 / 字幕扩展名。
///
/// 以下格式由 libmpv / FFmpeg 原生支持解码与解封装，无需额外插件：
/// - 视频：MP4 / MKV / AVI / WMV / FLV / MOV / RMVB / RM / TS / M2TS / WEBM / VOB / MPG / 3GP ...
/// - 音频：MP3 / FLAC / APE / AAC / M4A / WAV / WMA / OGG / OPUS / AC3 / DTS ...
/// - 字幕：SRT / ASS / SSA / SUB / IDX / SUP / SMI / VTT（libass 渲染）
library;

const Set<String> kVideoExtensions = {
  'mp4',
  'm4v',
  'mkv',
  'webm',
  'avi',
  'wmv',
  'asf',
  'flv',
  'f4v',
  'mov',
  'qt',
  'rm',
  'rmvb',
  'ts',
  'm2ts',
  'mts',
  'tp',
  'trp',
  'mpg',
  'mpeg',
  'mpe',
  'vob',
  'dat',
  '3gp',
  '3g2',
  'ogv',
  'ogm',
  'divx',
  'hevc',
  '265',
  'vp9',
  'pmp',
};

const Set<String> kAudioExtensions = {
  'mp3',
  'flac',
  'ape',
  'aac',
  'm4a',
  'wav',
  'wma',
  'ogg',
  'oga',
  'opus',
  'ac3',
  'dts',
  'mka',
  'tta',
  'tak',
  'aiff',
  'aif',
  'amr',
  'mid',
  'midi',
  'm4b',
  'm4p',
  'ra',
  'au',
};

const Set<String> kSubtitleExtensions = {
  'srt',
  'ass',
  'ssa',
  'sub',
  'idx',
  'sup',
  'smi',
  'vtt',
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

bool isSubtitleFile(String path) =>
    kSubtitleExtensions.contains(extensionOf(path));

/// 是否 M3U / M3U8 播放列表文件（忽略查询串与片段标识）。
bool isPlaylistFile(String path) {
  var candidate = path;
  final q = candidate.indexOf('?');
  if (q >= 0) candidate = candidate.substring(0, q);
  final h = candidate.indexOf('#');
  if (h >= 0) candidate = candidate.substring(0, h);
  final ext = extensionOf(candidate);
  return ext == 'm3u' || ext == 'm3u8';
}

/// 取路径最后一段作为显示名，兼容 `/` 与 `\`。
///
/// Android `content://` URI 会先去掉查询串再做百分号解码，并解析 `document/`
/// 之后的文档 id：先剥离 `primary:` 之类的卷前缀，再取最后一段文件名
/// （例如 `content://.../document/primary%3AMovies%2Ffoo.mkv` → `foo.mkv`）。
String displayNameOf(String path) {
  var normalized = path;
  if (normalized.startsWith('content://')) {
    // 查询参数需在解码前剥离，避免文件名里的 `%3F` 被误当成查询分隔符。
    final q = normalized.indexOf('?');
    if (q >= 0) normalized = normalized.substring(0, q);
    var decoded = normalized;
    try {
      decoded = Uri.decodeFull(normalized);
    } catch (_) {}
    const documentMarker = '/document/';
    final docIdx = decoded.indexOf(documentMarker);
    if (docIdx >= 0) {
      var documentId = decoded.substring(docIdx + documentMarker.length);
      // 文档 id 形如 `primary:Movies/foo.mkv`，卷前缀只到第一个冒号为止；
      // 文件名本身允许包含冒号（如 `foo:bar.mkv`），不能按最后一个冒号截断。
      final colon = documentId.indexOf(':');
      if (colon >= 0) documentId = documentId.substring(colon + 1);
      final slash = documentId.lastIndexOf('/');
      final tail = slash >= 0 ? documentId.substring(slash + 1) : documentId;
      if (tail.isNotEmpty) return tail;
    }
    final tail = decoded.substring(decoded.lastIndexOf('/') + 1);
    final colon = tail.indexOf(':');
    return colon >= 0 ? tail.substring(colon + 1) : tail;
  }
  normalized = path.replaceAll('\\', '/');
  final idx = normalized.lastIndexOf('/');
  return idx < 0 ? normalized : normalized.substring(idx + 1);
}
