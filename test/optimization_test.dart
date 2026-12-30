import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/drop_resolver.dart';
import 'package:lstormplayer/core/media_formats.dart';
import 'package:lstormplayer/core/media_scanner.dart';
import 'package:lstormplayer/core/storage.dart';

void main() {
  group('存储层：上次播放项', () {
    test('writeCurrentPath / readCurrentPath 往返（内存回退模式）', () async {
      final storage = AppStorage(null);
      expect(storage.readCurrentPath(), '');
      await storage.writeCurrentPath('/movies/a.mp4');
      expect(storage.readCurrentPath(), '/movies/a.mp4');
      await storage.writeCurrentPath('');
      expect(storage.readCurrentPath(), '');
    });
  });

  group('拖拽解析 resolveDroppedPaths', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('lstorm_drop_test_');
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test('媒体文件 / 字幕文件 / 不支持文件分别归类', () async {
      final video = '${temp.path}${Platform.pathSeparator}movie.mp4';
      final audio = '${temp.path}${Platform.pathSeparator}song.flac';
      final sub = '${temp.path}${Platform.pathSeparator}movie.srt';
      final other = '${temp.path}${Platform.pathSeparator}readme.txt';
      for (final p in [video, audio, sub, other]) {
        await File(p).writeAsString('x');
      }
      final r = await resolveDroppedPaths([video, audio, sub, other]);
      expect(r.media, containsAll([video, audio]));
      expect(r.media.length, 2);
      expect(r.subtitles, [sub]);
      expect(r.ignored, 1);
      expect(r.isEmpty, isFalse);
      expect(r.playlists, isEmpty);
    });

    test('M3U 播放列表单独归类而不当媒体播放', () async {
      final playlist = '${temp.path}${Platform.pathSeparator}list.m3u8';
      await File(playlist).writeAsString('#EXTM3U\n');
      final r = await resolveDroppedPaths([playlist]);
      expect(r.playlists, [playlist]);
      expect(r.media, isEmpty);
      expect(r.ignored, 0);
      expect(r.isEmpty, isFalse);
    });

    test('文件夹递归扫描收录其中的媒体文件', () async {
      final subDir = Directory('${temp.path}${Platform.pathSeparator}sub')
        ..createSync(recursive: true);
      final a = '${temp.path}${Platform.pathSeparator}a.mkv';
      final b = '${subDir.path}${Platform.pathSeparator}b.mp3';
      await File(a).writeAsString('x');
      await File(b).writeAsString('x');
      await File('${temp.path}${Platform.pathSeparator}note.txt')
          .writeAsString('x');
      final r = await resolveDroppedPaths([temp.path]);
      expect(r.media, containsAll([a, b]));
      expect(r.subtitles, isEmpty);
      expect(r.ignored, 0);
    });

    test('仅不支持的路径时 isEmpty 为 true 且 ignored 计数正确', () async {
      final other = '${temp.path}${Platform.pathSeparator}note.txt';
      await File(other).writeAsString('x');
      final r = await resolveDroppedPaths([other]);
      expect(r.isEmpty, isTrue);
      expect(r.ignored, 1);
    });
  });

  group('媒体排序 filterAndSortMedia', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('lstorm_sort_test_');
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test('按大小降序，大小相同按名称升序', () async {
      final big = '${temp.path}${Platform.pathSeparator}big.mp4';
      final smallA = '${temp.path}${Platform.pathSeparator}a_small.mp4';
      final smallB = '${temp.path}${Platform.pathSeparator}b_small.mp4';
      await File(big).writeAsBytes(List<int>.filled(64, 1));
      await File(smallA).writeAsBytes(List<int>.filled(8, 1));
      await File(smallB).writeAsBytes(List<int>.filled(8, 1));
      final sorted = filterAndSortMedia(
        [smallB, big, smallA],
        sortBy: 'size',
      );
      expect(sorted, [big, smallA, smallB]);
    });

    test('按修改时间降序，不存在的文件排在最后且不抛异常', () async {
      final older = '${temp.path}${Platform.pathSeparator}older.mp4';
      final newer = '${temp.path}${Platform.pathSeparator}newer.mp4';
      final missing = '${temp.path}${Platform.pathSeparator}missing_zzz.mp4';
      await File(older).writeAsString('x');
      await File(newer).writeAsString('x');
      await File(older).setLastModified(
        DateTime.now().subtract(const Duration(hours: 2)),
      );
      await File(newer).setLastModified(
        DateTime.now().subtract(const Duration(minutes: 5)),
      );
      final sorted = filterAndSortMedia(
        [missing, older, newer],
        sortBy: 'time',
      );
      expect(sorted.first, newer);
      expect(sorted[1], older);
      expect(sorted.last, missing);
    });

    test('关键词过滤不区分大小写且按名称排序', () async {
      final list = [
        '${temp.path}${Platform.pathSeparator}Beta_Sample.mp4',
        '${temp.path}${Platform.pathSeparator}alpha_sample.mp4',
        '${temp.path}${Platform.pathSeparator}other.mp4',
      ];
      final sorted = filterAndSortMedia(list, query: 'SAMPLE', sortBy: 'name');
      expect(sorted.length, 2);
      expect(displayNameOf(sorted.first), 'alpha_sample.mp4');
      expect(displayNameOf(sorted.last), 'Beta_Sample.mp4');
    });
  });
}
