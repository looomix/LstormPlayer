import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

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

/// 在后台 isolate 中扫描文件夹，避免大目录阻塞 UI 线程（媒体库使用）。
Future<List<String>> scanMediaFolderInIsolate(String root) {
  return compute(_scanTask, root);
}

/// 可取消的后台扫描任务：切换页面或重新扫描时调用 [cancel] 直接终止 isolate，
/// 避免旧目录的大扫描结果回来覆盖新状态。
class MediaScanTask {
  MediaScanTask._(this.future, this._cancel);

  final Future<List<String>> future;
  final void Function() _cancel;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _cancel();
  }
}

/// 启动可取消的媒体目录扫描（最多同时保留少量任务由调用方控制）。
MediaScanTask startMediaFolderScan(String root) {
  final receivePort = ReceivePort();
  final done = Completer<List<String>>();
  Isolate? isolate;
  var finished = false;

  void finish(List<String> result) {
    if (finished) return;
    finished = true;
    receivePort.close();
    if (!done.isCompleted) done.complete(result);
  }

  receivePort.listen((message) {
    if (message is List) {
      finish(message.whereType<String>().toList());
    } else {
      finish(<String>[]);
    }
  });

  Isolate.spawn<List<Object?>>(
    _scanIsolateEntry,
    <Object?>[receivePort.sendPort, root],
    // isolate 异常退出（未发送结果）时也会收到 null，避免扫描任务永远挂起。
    onExit: receivePort.sendPort,
  ).then((iso) {
    if (finished || done.isCompleted) {
      iso.kill(priority: Isolate.immediate);
    } else {
      isolate = iso;
    }
  }).catchError((_) {
    finish(<String>[]);
  });

  return MediaScanTask._(done.future, () {
    if (finished) return;
    finished = true;
    receivePort.close();
    isolate?.kill(priority: Isolate.immediate);
    isolate = null;
    if (!done.isCompleted) done.complete(<String>[]);
  });
}

void _scanIsolateEntry(List<Object?> args) {
  final sendPort = args[0] as SendPort;
  final root = args[1] as String;
  try {
    sendPort.send(_scanTask(root));
  } catch (_) {
    sendPort.send(<String>[]);
  }
}

List<String> _scanTask(String root) {
  final found = <String>[];
  const maxDepth = 6;
  const maxFiles = 2000;

  void walk(Directory dir, int depth) {
    if (depth > maxDepth || found.length >= maxFiles) return;
    List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final entity in entries) {
      if (found.length >= maxFiles) break;
      final name = displayNameOf(entity.path);
      if (name.startsWith('.')) continue;
      if (entity is Directory) {
        walk(entity, depth + 1);
      } else if (entity is File && isMediaFile(entity.path)) {
        found.add(entity.path);
      }
    }
  }

  walk(Directory(root), 0);
  found.sort();
  return found;
}

/// 搜索并按排序模式整理媒体列表（纯函数，供媒体库与单元测试使用）。
List<String> filterAndSortMedia(
  List<String> files, {
  String query = '',
  String sortBy = 'name',
}) {
  final q = query.trim().toLowerCase();
  final list = q.isEmpty
      ? List<String>.of(files)
      : files.where((f) {
          return displayNameOf(f).toLowerCase().contains(q) ||
              f.toLowerCase().contains(q);
        }).toList();
  switch (sortBy) {
    case 'time':
      list.sort((a, b) {
        try {
          final ta = File(a).statSync().modified;
          final tb = File(b).statSync().modified;
          return tb.compareTo(ta);
        } catch (_) {
          return displayNameOf(a).toLowerCase().compareTo(
                displayNameOf(b).toLowerCase(),
              );
        }
      });
    case 'size':
      list.sort((a, b) {
        try {
          final sa = File(a).lengthSync();
          final sb = File(b).lengthSync();
          return sb.compareTo(sa);
        } catch (_) {
          return 0;
        }
      });
    case 'path':
      list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    default:
      list.sort((a, b) => displayNameOf(a).toLowerCase().compareTo(
            displayNameOf(b).toLowerCase(),
          ));
  }
  return list;
}