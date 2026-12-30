import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lstormplayer/core/chapters.dart';
import 'package:lstormplayer/core/eq.dart';
import 'package:lstormplayer/core/lrc.dart';
import 'package:lstormplayer/core/m3u.dart';
import 'package:lstormplayer/core/media_scanner.dart';
import 'package:lstormplayer/core/models.dart';
import 'package:lstormplayer/core/playback_guards.dart';
import 'package:lstormplayer/core/playback_service.dart';
import 'package:lstormplayer/core/storage.dart';
import 'package:lstormplayer/core/subtitle_encoding.dart';
import 'package:lstormplayer/core/theme.dart';

void main() {
  group('播放列表拖拽索引换算', () {
    test('向上移动与向下移动分别映射到 mpv 占位索引', () {
      expect(playlistMoveTargetIndex(0, 2), 3);
      expect(playlistMoveTargetIndex(2, 0), 0);
      expect(playlistMoveTargetIndex(1, 1), 1);
      // 向下拖到末尾：to 等于原列表长度，mpv 接受该值并追加到末尾。
      expect(playlistMoveTargetIndex(0, 3), 4);
    });
  });

  group('M3U', () {
    test('解析绝对路径、EXTINF 标题、注释与空行', () {
      const content = '#EXTM3U\n'
          '#EXTINF:-1,我的电影\n'
          '/tmp/movie.mkv\n'
          '\n'
          '# 注释\n'
          '/tmp/song.mp3\n';
      final entries = parseM3u(content);
      expect(entries.length, 2);
      expect(entries[0].path, '/tmp/movie.mkv');
      expect(entries[0].title, '我的电影');
      expect(entries[1].path, '/tmp/song.mp3');
      expect(entries[1].title, isNull);
    });

    test('解析 file:// URI 与相对路径', () {
      final abs = '${Directory.systemTemp.path}${Platform.pathSeparator}b.mp4';
      final uri = Uri.file(abs).toString();
      final entries = parseM3u(
        '$uri\nsub/c.mkv\n',
        baseDir: Directory.systemTemp.path,
      );
      expect(entries.length, 2);
      expect(entries[0].path, abs);
      expect(entries[1].path, contains('c.mkv'));
    });

    test('解析时去重并保持顺序', () {
      final entries = parseM3u('/a.mp4\n/b.mp4\n/a.mp4\n');
      expect(entries.map((e) => e.path).toList(), ['/a.mp4', '/b.mp4']);
    });

    test('导出 M3U 再解析可还原路径', () {
      final sep = Platform.pathSeparator;
      final p1 = '${Directory.systemTemp.path}${sep}a b.mp4';
      final p2 = '${Directory.systemTemp.path}$sep中文.mkv';
      final text = buildM3u([p1, p2]);
      expect(text.startsWith('#EXTM3U'), isTrue);
      final parsed = parseM3u(text);
      expect(parsed.map((e) => e.path).toList(), [p1, p2]);
    });

    test('decodeM3uBytes 处理 UTF-8 BOM 与 UTF-16LE BOM', () {
      final utf8Bom = [0xEF, 0xBB, 0xBF, ...utf8.encode('/a.mp4')];
      expect(decodeM3uBytes(utf8Bom), '/a.mp4');
      final utf16 = [0xFF, 0xFE, 0x2F, 0x00, 0x61, 0x00];
      expect(decodeM3uBytes(utf16), '/a');
    });

    test('dedupePaths / removeMissingFiles / sortPaths', () {
      expect(dedupePaths([' a ', 'b', 'a', '']), ['a', 'b']);
      final kept = removeMissingFiles(
        ['/ok.mp4', '/gone.mp4', 'content://media/1'],
        (p) => p == '/ok.mp4',
      );
      expect(kept, ['/ok.mp4', 'content://media/1']);
      final sorted = sortPaths(['/b/z.mp4', '/a/a.mp4'], PlaylistSort.name);
      expect(sorted, ['/a/a.mp4', '/b/z.mp4']);
    });

    test('isContentUri', () {
      expect(isContentUri('content://media/external/video/1'), isTrue);
      expect(isContentUri('/sdcard/a.mp4'), isFalse);
    });
  });

  group('LRC 歌词', () {
    test('解析多时间标签与毫秒', () {
      final lines = parseLrc(
        '[ti:标题]\n'
        '[00:01.50]第一句\n'
        '[00:02.123][00:05.00]重复句\n'
        '[01:00]无分秒\n',
      );
      expect(lines.length, 4);
      expect(lines[0].ms, 1500);
      expect(lines[0].text, '第一句');
      expect(lines[1].ms, 2123);
      expect(lines[2].ms, 5000);
      expect(lines[3].ms, 60000);
    });

    test('lrcIndexAt 定位当前行', () {
      final lines = parseLrc('[00:01.00]a\n[00:03.50]b\n[00:10.00]c\n');
      expect(lrcIndexAt(lines, 0), -1);
      expect(lrcIndexAt(lines, 1000), 0);
      expect(lrcIndexAt(lines, 3499), 0);
      expect(lrcIndexAt(lines, 3500), 1);
      expect(lrcIndexAt(lines, 999999), 2);
      expect(lrcIndexAt(const [], 100), -1);
    });

    test('pickLrcName 匹配同名与 <媒体名>.lrc，不误匹配其它文件', () {
      expect(
        pickLrcName('movie.mkv', ['movie.srt', 'movie.lrc', 'other.lrc']),
        'movie.lrc',
      );
      expect(
        pickLrcName('movie.mkv', ['movie.mkv.lrc', 'movie2.lrc']),
        'movie.mkv.lrc',
      );
      expect(pickLrcName('movie.mkv', ['movie2.lrc']), isNull);
    });
  });

  group('字幕编码探测', () {
    test('UTF-8 BOM 与纯 UTF-8', () {
      expect(
        detectSubtitleEncoding([0xEF, 0xBB, 0xBF, 0x61]).encoding,
        'utf-8',
      );
      expect(detectSubtitleEncoding(utf8.encode('你好世界')).encoding, 'utf-8');
    });

    test('非法 UTF-8 的 GBK 字节归入 gb18030', () {
      // "你好" 的 GBK 编码：C4 E3 BA C3
      final gbk = [0xC4, 0xE3, 0xBA, 0xC3];
      final d = detectSubtitleEncoding(gbk);
      expect(d.encoding, 'gb18030');
      expect(encodingToSetting(d.encoding), 'gb18030');
    });

    test('超长字幕采样不会在多字节字符中间截断', () {
      final bytes = <int>[0x61, 0xE4, 0xBD, 0xA0, 0xE5, 0xA5, 0xBD];
      final sample = subtitleEncodingSample(bytes, maxBytes: 2);
      expect(sample, [0x61]);
      expect(utf8.decode(sample), 'a');
      expect(subtitleEncodingSample(bytes, maxBytes: 4), bytes.sublist(0, 4));
    });

    test('UTF-16 BOM 与 encodingToSetting', () {
      expect(detectSubtitleEncoding([0xFF, 0xFE, 0x41, 0x00]).encoding,
          'utf-16le');
      expect(encodingToSetting('gbk'), 'gb18030');
      expect(encodingToSetting('utf-8'), 'utf-8');
      expect(encodingToSetting('utf-16le'), 'utf-16le');
      expect(encodingToSetting('utf-16be'), 'utf-16be');
      expect(encodingToSetting('unknown'), 'auto');
    });
  });

  group('章节解析', () {
    test('解析并排序 mpv chapter-list JSON', () {
      final chapters = parseChapters(
        '[{"title":"片头","time":0},{"title":"正片","time":12.5},'
        '{"title":"","time":3600},{"bad":true}]',
      );
      expect(chapters.length, 3);
      expect(chapters[1].startMs, 12500);
      expect(chapters[2].label, '未命名章节');
    });

    test('非法 JSON 返回空列表', () {
      expect(parseChapters('not json'), isEmpty);
      expect(parseChapters(null), isEmpty);
      expect(parseChapters('{"a":1}'), isEmpty);
    });

    test('chapterIndexAt', () {
      const chapters = [
        Chapter(title: 'a', startMs: 0),
        Chapter(title: 'b', startMs: 5000),
      ];
      expect(chapterIndexAt(chapters, -1), -1);
      expect(chapterIndexAt(chapters, 0), 0);
      expect(chapterIndexAt(chapters, 4999), 0);
      expect(chapterIndexAt(chapters, 5000), 1);
      expect(chapterIndexAt(const [], 100), -1);
    });
  });

  group('音频滤镜', () {
    test('buildEqualizerFilter 忽略 0dB 频段', () {
      final f = buildEqualizerFilter([6, 0, 0, 2, 0, 0, 0, 0, 0, 0]);
      expect(f, contains('f=31'));
      expect(f, contains('g=6.0'));
      expect(f, contains('f=250'));
      expect(f.split(',').length, 2);
    });

    test('buildAudioFilter 组合 EQ 与 loudnorm', () {
      // 无滤镜时必须返回空串：mpv 用空串清空 af 滤镜链，`lavfi=[]` 是非法滤镜图。
      expect(
        buildAudioFilter(eqPresetId: 'off', loudNorm: false),
        '',
      );
      final onlyLoud = buildAudioFilter(eqPresetId: 'off', loudNorm: true);
      expect(onlyLoud, contains('loudnorm=I=-16'));
      final both = buildAudioFilter(eqPresetId: 'bass', loudNorm: true);
      expect(both, contains('equalizer=f=31'));
      expect(both, contains('loudnorm'));
      expect(both.startsWith('lavfi=['), isTrue);
      expect(both.endsWith(']'), isTrue);
    });

    test('音画参数格式化', () {
      expect(formatAudioDelay(-250), '-0.250');
      expect(formatAudioDelay(1000), '1.000');
      expect(audioChannelsValue(true), 'stereo');
      expect(audioChannelsValue(false), 'auto-safe');
    });
  });

  group('设置与数据模型', () {
    test('新增字段 JSON 往返与默认值', () {
      const s = AppSettings(
        eqPreset: 'rock',
        toneMapping: 'bt.2390',
        shaderPreset: 'cas',
        aspectMode: '4:3',
        audioDelayMs: 120,
        subtitleColor: '80D8FF',
        preferredAudioLang: 'en',
        keepScreenOn: false,
      );
      final decoded = AppSettings.fromJson(s.toJson());
      expect(decoded.eqPreset, 'rock');
      expect(decoded.toneMapping, 'bt.2390');
      expect(decoded.shaderPreset, 'cas');
      expect(decoded.aspectMode, '4:3');
      expect(decoded.audioDelayMs, 120);
      expect(decoded.subtitleColor, '80D8FF');
      expect(decoded.preferredAudioLang, 'en');
      expect(decoded.keepScreenOn, false);
    });

    test('非法新增字段回退默认值', () {
      final s = AppSettings.fromJson({
        'eqPreset': 'nope',
        'toneMapping': 'xxx',
        'shaderPreset': 'bad',
        'aspectMode': '9:16',
        'subtitleColor': 'zzzzzz',
        'audioDelayMs': 999999,
        'hardwareDecode': 'weird',
        'subtitleEncoding': 'latin1',
        'language': 'xx',
      });
      expect(s.eqPreset, 'off');
      expect(s.toneMapping, 'off');
      expect(s.shaderPreset, 'off');
      expect(s.aspectMode, 'auto');
      expect(s.subtitleColor, 'FFFFFF');
      expect(s.audioDelayMs, 10000);
      expect(s.hardwareDecode, 'auto-safe');
      expect(s.subtitleEncoding, 'auto');
      expect(s.language, 'zh');
      expect(s.hasVideoEnhancement, isFalse);
      // audioDelayMs 被夹紧到 10000，因此存在音频调校。
      expect(s.hasAudioTuning, isTrue);
    });

    test('hasVideoEnhancement / hasAudioTuning', () {
      const s = AppSettings(toneMapping: 'spline');
      expect(s.hasVideoEnhancement, isTrue);
      const a = AppSettings(eqPreset: 'pop');
      expect(a.hasAudioTuning, isTrue);
      const p = AppSettings(pitchCorrection: false);
      expect(p.hasAudioTuning, isTrue);
    });

    test('书签 / 统计 / 轨道记忆 / 窗口状态 JSON 往返', () {
      const b = Bookmark(positionMs: 1500, note: '名场面', createdAt: 42);
      final b2 = Bookmark.fromJson(b.toJson());
      expect(b2.positionMs, 1500);
      expect(b2.note, '名场面');
      const st = PlayStat(playCount: 3, watchedMs: 9000, lastPlayedAt: 7);
      final st2 = PlayStat.fromJson(st.toJson());
      expect(st2.playCount, 3);
      expect(st2.watchedMs, 9000);
      const tm = TrackMemory(audioId: '1', subtitleId: '2');
      expect(TrackMemory.fromJson(tm.toJson()).subtitleId, '2');
      const wb =
          WindowBounds(x: 10, y: 20, width: 1280, height: 800, maximized: true);
      final wb2 = WindowBounds.fromJson(wb.toJson());
      expect(wb2.width, 1280);
      expect(wb2.maximized, isTrue);
    });
  });

  group('存储层 v2', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('读写新集合：书签 / 轨道记忆 / 统计 / 窗口状态', () async {
      final storage = await AppStorage.load();
      await storage.writeBookmarks({
        '/a.mp4': [const Bookmark(positionMs: 1000, note: 'x', createdAt: 1)],
      });
      expect(storage.readBookmarks()['/a.mp4']!.first.positionMs, 1000);

      await storage.writeTrackMemory({
        '/a.mp4': const TrackMemory(audioId: '1', subtitleId: 'no'),
      });
      expect(storage.readTrackMemory()['/a.mp4']!.subtitleId, 'no');

      await storage.writeStats({
        '/a.mp4':
            const PlayStat(playCount: 2, watchedMs: 5000, lastPlayedAt: 9),
      });
      expect(storage.readStats()['/a.mp4']!.playCount, 2);

      await storage.writeWindowBounds(
        const WindowBounds(x: 1, y: 2, width: 1000, height: 700),
      );
      final wb = storage.readWindowBounds();
      expect(wb, isNotNull);
      expect(wb!.width, 1000);
    });

    test('损坏的书签 / 统计数据不会抛异常', () async {
      SharedPreferences.setMockInitialValues({
        'sp.bookmarks.v1': '{bad json',
        'sp.stats.v1': '[]',
        'sp.window.v1': '{"w": 10}',
      });
      final storage = await AppStorage.load();
      expect(storage.readBookmarks(), isEmpty);
      expect(storage.readStats(), isEmpty);
      expect(storage.readWindowBounds(), isNull);
    });
  });

  group('自定义主题', () {
    test('导出再导入保持关键颜色', () {
      final json = jsonEncode(StormPalette.midnight.toJson());
      final parsed = StormPalette.tryFromJson(json);
      expect(parsed, isNotNull);
      expect(parsed!.accent, StormPalette.midnight.accent);
      expect(parsed.background, StormPalette.midnight.background);
      expect(StormPalette.isCustomId(parsed.id), isTrue);
    });

    test('非法主题返回 null，fromSettings 回退内置皮肤', () {
      expect(StormPalette.tryFromJson('nope'), isNull);
      expect(StormPalette.tryFromJson('{"label":""}'), isNull);
      const s = AppSettings(skinId: 'custom:坏了', customSkinJson: '{bad');
      expect(StormPalette.fromSettings(s).id, kSkinClassicBlue);
    });
  });

  group('媒体库搜索排序与诊断', () {
    test('filterAndSortMedia 按名称过滤与排序', () {
      final files = ['/b/Zeta.mp4', '/a/alpha.mp4', '/c/beta.mkv'];
      final res = filterAndSortMedia(files, query: 'ta', sortBy: 'name');
      expect(res.length, 2);
      expect(res.first, contains('beta'));
      expect(res.last, contains('Zeta'));
      final all = filterAndSortMedia(files, sortBy: 'path');
      expect(all.first, '/a/alpha.mp4');
    });

    test('buildDiagnostics 输出关键字段且不含敏感信息', () {
      final text = buildDiagnostics(
        settings: const AppSettings(eqPreset: 'bass'),
        appVersion: '2.0.0',
        engine: 'libmpv',
        mediaCount: 3,
        resumeCount: 2,
        favoriteCount: 1,
        libraryFolderCount: 1,
        bookmarkCount: 4,
      );
      expect(text, contains('LstormPlayer 诊断信息'));
      expect(text, contains('版本: 2.0.0'));
      expect(text, contains('均衡器: bass'));
      expect(text, contains('书签: 4'));
    });
  });
}
