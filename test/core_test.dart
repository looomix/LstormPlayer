import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stormplayer/core/format.dart';
import 'package:stormplayer/core/models.dart';
import 'package:stormplayer/core/storage.dart';
import 'package:stormplayer/core/subtitle_finder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('format', () {
    test('formatDuration', () {
      expect(formatDuration(Duration.zero), '00:00');
      expect(formatDuration(const Duration(seconds: 75)), '01:15');
      expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
          '1:02:03');
      expect(formatDuration(const Duration(seconds: -5)), '00:00');
    });

    test('formatRate', () {
      expect(formatRate(1.0), '1.0');
      expect(formatRate(1.25), '1.25');
      expect(formatRate(2.0), '2.0');
    });

    test('formatSignedSeconds', () {
      expect(formatSignedSeconds(10), '+10s');
      expect(formatSignedSeconds(-5), '-5s');
      expect(formatSignedSeconds(0), '+0s');
    });
  });

  group('AppSettings', () {
    test('JSON 往返保持所有字段', () {
      const s = AppSettings(
        resumePlayback: false,
        autoSubtitle: false,
        skinId: kSkinMidnight,
        subtitleFontSize: 30,
        subtitleBottom: 120,
        subtitleDelayMs: 500,
        subtitleBorder: 5.5,
        subtitleFontFamily: 'Microsoft YaHei',
        keepAssStyle: true,
        brightness: 10,
        contrast: -5,
        saturation: 12,
        gamma: 3,
        sharpen: 0.4,
        deinterlace: true,
        volume: 80,
        rate: 1.5,
        playlistMode: 'loop',
      );
      final back = AppSettings.fromJson(s.toJson());
      expect(back.toJson(), s.toJson());
    });

    test('非法值被夹紧或回退到默认值', () {
      final s = AppSettings.fromJson({
        'skinId': 'not-a-skin',
        'subtitleFontSize': 999,
        'subtitleBorder': 999,
        'subtitleFontFamily': 12345,
        'brightness': -999,
        'sharpen': 5,
        'volume': -20,
        'playlistMode': 'bogus',
      });
      expect(s.skinId, kSkinClassicBlue);
      expect(s.subtitleFontSize, 48);
      expect(s.subtitleBorder, 8);
      expect(s.subtitleFontFamily, '');
      expect(s.brightness, -100);
      expect(s.sharpen, 1);
      expect(s.volume, 0);
      expect(s.playlistMode, 'none');
    });

    test('presetId 与 applyPreset', () {
      const s = AppSettings();
      expect(s.presetId, 'standard');
      final vivid = s.applyPreset(kVideoPresets[1]);
      expect(vivid.presetId, 'vivid');
      expect(vivid.hasVideoEnhancement, isTrue);
      expect(s.hasVideoEnhancement, isFalse);
      expect(s.applyPreset(kVideoPresets.last).presetId, 'sharp');
    });
  });

  group('SubtitleFinder.pickBest', () {
    test('完全同名优先于带语言后缀', () {
      expect(
        SubtitleFinder.pickBest(
          'movie.mkv',
          ['movie.zh.ass', 'movie.srt', 'movie2.srt', 'other.srt'],
        ),
        'movie.srt',
      );
    });

    test('中文语言后缀优先于英文', () {
      expect(
        SubtitleFinder.pickBest(
          'movie.mkv',
          ['movie.en.srt', 'movie.zh.ass', 'movie.chs.srt'],
        ),
        'movie.zh.ass',
      );
    });

    test('支持 zh-CN 等复合语言标记', () {
      expect(
        SubtitleFinder.pickBest('movie.mkv', ['movie.zh-CN.srt']),
        'movie.zh-CN.srt',
      );
    });

    test('不会误匹配同前缀的其它影片', () {
      expect(
        SubtitleFinder.pickBest('movie.mkv', ['movie2.srt', 'moviex.ass']),
        isNull,
      );
    });

    test('忽略大小写，同名时 ASS 优先于 SRT', () {
      expect(
        SubtitleFinder.pickBest('movie.mkv', ['Movie.ASS', 'movie.srt']),
        'Movie.ASS',
      );
    });

    test('没有字幕时返回 null', () {
      expect(SubtitleFinder.pickBest('movie.mkv', ['a.txt', 'b.mp4']), isNull);
    });
  });

  group('AppStorage', () {
    test('设置 / 续播 / 播放列表 / 媒体库读写往返', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await AppStorage.load();
      const settings = AppSettings(skinId: kSkinAnniversary, volume: 42);
      await storage.writeSettings(settings);
      expect(storage.readSettings().skinId, kSkinAnniversary);
      expect(storage.readSettings().volume, 42);

      await storage.writeResume({
        '/a.mp4': const ResumeEntry(
          positionMs: 12000,
          durationMs: 60000,
          updatedAt: 1,
        ),
      });
      expect(storage.readResume()['/a.mp4']?.positionMs, 12000);

      await storage.writePlaylist(['/a.mp4', '/b.mkv']);
      expect(storage.readPlaylist(), ['/a.mp4', '/b.mkv']);

      await storage.writeFolders(['/videos']);
      expect(storage.readFolders(), ['/videos']);

      await storage.writeFavorites(['/a.mp4']);
      expect(storage.readFavorites(), ['/a.mp4']);

      await storage.writeRecent(['/a.mp4']);
      expect(storage.readRecent(), ['/a.mp4']);
    });

    test('损坏的数据不会抛异常，退回默认值', () async {
      SharedPreferences.setMockInitialValues({
        'sp.settings.v1': '{broken',
        'sp.playlist.v1': '"not-a-list"',
        'sp.resume.v1': '{"bad": 123}',
        'sp.library.folders.v1': 'null',
      });
      final storage = await AppStorage.load();
      expect(storage.readSettings().skinId, kSkinClassicBlue);
      expect(storage.readPlaylist(), isEmpty);
      expect(storage.readResume(), isEmpty);
      expect(storage.readFolders(), isEmpty);
    });
  });
}