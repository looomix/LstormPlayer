/// 播放控制器与平台层无关的纯状态机，便于单元测试与回归门禁。
library;

/// 递增请求序号：异步操作（打开 / 切集 / 切轨）完成时只接受最新一次结果。
class RequestGate {
  int _value = 0;

  int get value => _value;

  /// 开始一次新请求并返回它的序号。
  int begin() => ++_value;

  /// 作废所有进行中的请求（例如清空播放列表）。
  void invalidate() => _value++;

  bool isCurrent(int token) => token == _value;
}

/// 前后台 / 音频焦点策略：
/// - 切后台时立即记录“不要恢复播放”，回前台不自动唤醒；
/// - 被来电等抢占时，只有抢占前确实在播放才允许恢复，避免重复恢复；
/// - 屏幕常亮仅在“开启 + 播放中 + 前台”同时满足时启用。
class PlaybackLifecyclePolicy {
  bool _paused = false;
  bool _resumeAfterInterruption = false;

  bool get paused => _paused;
  bool get resumeAfterInterruption => _resumeAfterInterruption;

  void setPaused(bool paused) {
    _paused = paused;
    if (paused) _resumeAfterInterruption = false;
  }

  /// 记录音频焦点被抢占前的播放状态。
  void onInterruption(bool wasPlaying) {
    _resumeAfterInterruption = _resumeAfterInterruption || wasPlaying;
  }

  void clearInterruption() => _resumeAfterInterruption = false;

  /// 焦点归还时是否应该恢复播放（消费一次恢复标记，避免重复恢复）。
  bool consumeResume({required bool currentlyPlaying}) {
    final should = _resumeAfterInterruption;
    _resumeAfterInterruption = false;
    return should && !_paused && !currentlyPlaying;
  }

  bool shouldKeepScreenOn({
    required bool settingEnabled,
    required bool playing,
  }) =>
      settingEnabled && !_paused && playing;
}

/// 把任意角度归一化到 [0, 360)；负角度也能得到正确结果。
int normalizeRotation(int degrees) => ((degrees % 360) + 360) % 360;

/// 顺时针旋转 90°（会话级旋转状态机的单步推进）。
int rotateClockwise90(int degrees) => normalizeRotation(degrees + 90);

/// 把「移除后最终落点索引」换算为 mpv `playlist-move <from> <to>` 的 to。
///
/// 拖拽排序回调给出的 [desiredIndex] 是移除源项后目标项所在的最终索引；
/// 而 mpv 的 to 是原播放列表中“插到该项之前”的占位索引：向下移动时
/// 落点比占位索引小 1，因此需要 +1；拖到列表末尾时 to 等于列表长度，
/// mpv 允许该索引（等价于追加到末尾）。
int playlistMoveTargetIndex(int from, int desiredIndex) =>
    from < desiredIndex ? desiredIndex + 1 : desiredIndex;
