import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// 通过系统保存对话框把文本内容写入用户选择的位置。
///
/// file_picker 各平台行为不一致：
/// - Android / iOS：必须传入 [bytes]，由平台侧直接写入并返回目标路径（取消返回 null）；
/// - Windows / Linux：桌面 `saveFile` 会忽略 [bytes]，只返回路径，需要调用方自己落盘；
/// - macOS：桌面实现传入 `bytes` 会直接抛出 UnsupportedError。
///
/// 因此桌面端一律不传 [bytes]，拿到路径后再写入文件；移动端传入 UTF-8
/// [bytes]，避免错误地对 `content://` URI 调用 `File.writeAsString`。
Future<String?> saveTextFile({
  required String dialogTitle,
  required String fileName,
  required String text,
}) async {
  final isMobile = Platform.isAndroid || Platform.isIOS;
  final path = await FilePicker.platform.saveFile(
    dialogTitle: dialogTitle,
    fileName: fileName,
    bytes: isMobile ? Uint8List.fromList(utf8.encode(text)) : null,
  );
  if (path == null) return null;
  if (!isMobile) {
    await File(path).writeAsString(text, flush: true);
  }
  return path;
}