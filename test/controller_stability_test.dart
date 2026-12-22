import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/playback_guards.dart';

void main() {
  group('快速切集 / 切音轨请求序号（竞态保护）', () {
    test('连续发起三次打开，只有最后一次结果被接受', () {
      final gate = RequestGate();
      final a = gate.begin();
      final b = gate.begin();
      final c = gate.begin();
      expect(gate.isCurrent(a), isFalse);
      expect(gate.isCurrent(b), isFalse);
      expect(gate.isCurrent(c), isTrue);
    });

    test('invalidate 会作废旧请求（清空播放列表场景）', () {
      final gate = RequestGate();
      final token = gate.begin();
      gate.invalidate();
      expect(gate.isCurrent(token), isFalse);
    });

    test('打开与音轨选择使用彼此独立的序号', () {
      final open = RequestGate();
      final track = RequestGate();
      final openToken = open.begin();
      final trackToken = track.begin();
      expect(open.isCurrent(openToken), isTrue);
      expect(track.isCurrent(trackToken), isTrue);
      open.begin();
      expect(track.isCurrent(trackToken), isTrue, reason: '切集不应让音轨选择结果失效到错误状态');
    });
  });

  group('控制器生命周期 / 音频焦点 / 屏幕常亮策略', () {
    test('切后台会清除焦点归还后的自动恢复并关闭常亮，回前台不自动恢复', () {
      final p = PlaybackLifecyclePolicy();
      p.onInterruption(true);
      p.setPaused(true);
      expect(p.resumeAfterInterruption, isFalse);
      expect(
          p.shouldKeepScreenOn(settingEnabled: true, playing: true), isFalse);
      p.setPaused(false);
      expect(p.consumeResume(currentlyPlaying: false), isFalse);
      expect(p.shouldKeepScreenOn(settingEnabled: true, playing: true), isTrue);
    });

    test('来电前暂停的播放器不会在焦点归还后意外恢复', () {
      final p = PlaybackLifecyclePolicy();
      p.onInterruption(false);
      expect(p.consumeResume(currentlyPlaying: false), isFalse);
    });

    test('焦点归还只恢复一次，重复事件不会重复播放', () {
      final p = PlaybackLifecyclePolicy();
      p.onInterruption(true);
      expect(p.consumeResume(currentlyPlaying: false), isTrue);
      expect(p.consumeResume(currentlyPlaying: false), isFalse);
    });

    test('用户关闭常亮后即使正在播放也不保持亮屏', () {
      final p = PlaybackLifecyclePolicy();
      expect(
          p.shouldKeepScreenOn(settingEnabled: false, playing: true), isFalse);
    });
  });

  group('旋转恢复', () {
    test('连续旋转 4 次回到 0°', () {
      var deg = 0;
      for (var i = 0; i < 4; i++) {
        deg = rotateClockwise90(deg);
      }
      expect(deg, 0);
    });

    test('负角度与超过 360° 均归一化到合法区间', () {
      expect(normalizeRotation(-90), 270);
      expect(normalizeRotation(450), 90);
      expect(normalizeRotation(0), 0);
    });
  });
}
