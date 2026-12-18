
import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/eq.dart';
import 'package:lstormplayer/core/m3u.dart';
import 'package:lstormplayer/core/models.dart';
import 'package:lstormplayer/core/theme.dart';

void main() {
  group('AppSettings.fromJson 容错', () {
    test('单个字段类型错误时仅该字段回退，其余字段照常生效', () {
      final s = AppSettings.fromJson(<String, dynamic>{
        'resumePlayback': 'yes', // 非法类型 → 默认 true
        'autoSubtitle': 0, // 非法类型 → 默认 true
        'subtitleBold': 1, // 非法类型 → 默认 true
        'keepAssStyle': 'true', // 非法类型 → 默认 false
        'volume': 42.0, // 合法字段保留
        'rate': 1.5,
        'skinId': 'midnight',
        'subtitleColor': 'zzzzzz', // 非法颜色 → FFFFFF
        'preferredAudioLang': 123, // 非法类型 → zh
        'preferredSubtitleLang': '  EN-us  ', // 规范化
      });
      expect(s.resumePlayback, isTrue);
      expect(s.autoSubtitle, isTrue);
      expect(s.subtitleBold, isTrue);
      expect(s.keepAssStyle, isFalse);
      expect(s.volume, 42.0);
      expect(s.rate, 1.5);
      expect(s.skinId, 'midnight');
      expect(s.subtitleColor, 'FFFFFF');
      expect(s.preferredAudioLang, 'zh');
      expect(s.preferredSubtitleLang, 'en-us');
    });

    test('数值超出范围会被夹紧', () {
      final s = AppSettings.fromJson(<String, dynamic>{
        'volume': 999,
        'rate': 0.01,
        'subtitleFontSize': 999,
        'audioDelayMs': -99999,
        'subtitleDelayMs': 999999,
      });
      expect(s.volume, 100);
      expect(s.rate, 0.25);
      expect(s.subtitleFontSize, 48);
      expect(s.audioDelayMs, -10000);
      expect(s.subtitleDelayMs, 30000);
    });
  });

  group('StormPalette.tryFromJson 容错', () {
    test('isDark 类型错误时按深色处理且不崩溃', () {
      final p = StormPalette.tryFromJson(
        '{"label":"测试主题","isDark":"yes","accent":-5,"description":123}',
      );
      expect(p, isNotNull);
      expect(p!.id, 'custom:测试主题');
      expect(p.isDark, isTrue);
      expect(p.accent.toARGB32(), 0);
      expect(p.description, '用户导入的主题');
    });

    test('空或过长名称返回 null', () {
      expect(StormPalette.tryFromJson('{"label":"   "}'), isNull);
      final long = 'a' * 41;
      expect(StormPalette.tryFromJson('{"label":"$long"}'), isNull);
    });
  });

  group('其他纯函数回归', () {
    test('空音频滤镜链返回空串以便 mpv 清空滤镜', () {
      expect(buildAudioFilter(eqPresetId: 'off', loudNorm: false), '');
      expect(buildAudioFilter(eqPresetId: '不存在', loudNorm: false), '');
    });

    test('content:// URI 在失效清理与去重中被保留', () {
      const uri = 'content://com.android.externalstorage.documents/document/primary%3AMovies%2Fa.mkv';
      final kept = removeMissingFiles(
        [uri, '/not/exist.mkv', ''],
        (_) => false,
      );
      expect(kept, [uri]);
      expect(dedupePaths([uri, ' $uri ', '/a.mp4', '/a.mp4']), [uri, '/a.mp4']);
    });
  });
}