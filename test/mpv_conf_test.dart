import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/mpv_conf.dart';

void main() {
  group('parseMpvConf', () {
    test('解析 key=value 与注释', () {
      final r = parseMpvConf('''
# 注释行
volume=80
sub-font-size = 48   # 行内注释

speed=1.25
''');
      expect(r.accepted.length, 3);
      expect(r.accepted[0].key, 'volume');
      expect(r.accepted[0].value, '80');
      expect(r.accepted[1].value, '48');
      expect(r.accepted[2].key, 'speed');
      expect(r.rejectedKeys, isEmpty);
      expect(r.blockedLines, 0);
    });

    test('拒绝白名单外属性（vo/hwdec/网络相关）', () {
      final r = parseMpvConf('''
vo=gpu
hwdec=vaapi
http-proxy=http://example.com
volume=70
''');
      expect(r.accepted.length, 1);
      expect(r.accepted.single.key, 'volume');
      expect(r.rejectedKeys, containsAll(['vo', 'hwdec', 'http-proxy']));
    });

    test('支持 key value 空格写法', () {
      final r = parseMpvConf('brightness 10\ngamma -5');
      expect(r.accepted.length, 2);
      expect(r.accepted[0].key, 'brightness');
      expect(r.accepted[0].value, '10');
    });

    test('非法行被计数', () {
      final r = parseMpvConf('volume=80\nthislinehasnovalue\n=bad');
      expect(r.accepted.length, 1);
      expect(r.blockedLines, 2);
    });

    test('颜色值 # 不被误判为行内注释', () {
      final r = parseMpvConf('sub-color=#FFCC00\nsub-back-color=#000000  # 注释');
      expect(r.accepted.length, 2);
      expect(r.accepted[0].value, '#FFCC00');
      expect(r.accepted[1].value, '#000000');
      expect(r.blockedLines, 0);
    });

    test('collapseMpvConf 同键取最后一次', () {
      final r = parseMpvConf('volume=80\nvolume=55');
      final map = collapseMpvConf(r.accepted);
      expect(map.length, 1);
      expect(map['volume'], '55');
    });
  });
}
