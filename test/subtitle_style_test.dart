import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/subtitle_style.dart';

void main() {
  group('subtitleBottomToMpvPos', () {
    test('默认值 96 映射到 mpv 默认 100', () {
      expect(subtitleBottomToMpvPos(96), closeTo(100, 0.01));
    });

    test('距底部越大，mpv sub-pos 越小', () {
      expect(subtitleBottomToMpvPos(200), lessThan(subtitleBottomToMpvPos(96)));
      expect(subtitleBottomToMpvPos(24), greaterThan(subtitleBottomToMpvPos(96)));
    });

    test('结果被夹在 mpv 合法区间 [0,150]', () {
      expect(subtitleBottomToMpvPos(-1000), 150); // 贴近底部 → sub-pos 上限
      expect(subtitleBottomToMpvPos(10000), 0); // 远离底部 → sub-pos 下限
      expect(subtitleBottomToMpvPos(0), lessThanOrEqualTo(150));
    });
  });

  group('subtitleColorToMpv', () {
    test('6 位颜色转换为 #RRGGBB', () {
      expect(subtitleColorToMpv('ffcc00'), '#FFCC00');
      expect(subtitleColorToMpv('#12AB34'), '#12AB34');
    });

    test('非法输入回退白色', () {
      expect(subtitleColorToMpv('bogus'), '#FFFFFF');
      expect(subtitleColorToMpv('12345'), '#FFFFFF');
    });
  });

  test('subtitleBoldToMpv', () {
    expect(subtitleBoldToMpv(true), 'yes');
    expect(subtitleBoldToMpv(false), 'no');
  });

  group('subtitleBorderToMpv', () {
    test('保留一位小数', () {
      expect(subtitleBorderToMpv(3), '3.0');
      expect(subtitleBorderToMpv(4.25), '4.3');
    });

    test('夹在 [0,8]', () {
      expect(subtitleBorderToMpv(-5), '0.0');
      expect(subtitleBorderToMpv(100), '8.0');
    });
  });

  group('subtitleAssOverrideToMpv', () {
    test('保留 ASS 样式与覆盖的语义方向相反', () {
      expect(subtitleAssOverrideToMpv(true), 'no');
      expect(subtitleAssOverrideToMpv(false), 'yes');
    });
  });

  group('subtitleFontToMpv', () {
    test('空值回退到 sans-serif', () {
      expect(subtitleFontToMpv(''), 'sans-serif');
      expect(subtitleFontToMpv('   '), 'sans-serif');
    });

    test('字体会去除首尾空白', () {
      expect(subtitleFontToMpv('  Microsoft YaHei  '), 'Microsoft YaHei');
    });
  });
}
