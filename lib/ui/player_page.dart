// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io' show Directory, File, Platform;
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../core/chapters.dart';
import '../core/device_picker.dart';
import '../core/drop_resolver.dart';
import '../core/format.dart';
import '../core/media_formats.dart';
import '../core/pip_service.dart';
import '../core/player_controller.dart';
import '../core/theme.dart';
import '../core/window_service.dart';
import 'widgets/track_sheet.dart';
import 'widgets/video_settings_sheet.dart';
import '../core/l10n/l10n.dart';

enum _PanMode { none, seek, volume, brightness }

/// 播放页：Video 渲染 + 自定义控制层 + 手势 / 快捷键 / 画质增强 / 画中画。
///
/// 桌面快捷键：
/// - 空格 / K：播放/暂停 · ← / →：±10 秒 · ↑ / ↓：音量 ±5
/// - M：静音 · F：全屏 · S：截图 · [ / ]：字幕延迟 ∓100ms · Esc：退出全屏或返回
///
/// 移动端手势：
/// - 单击显隐控制栏 · 双击播放/暂停 · 长按 2.0x 倍速
/// - 横向拖动：快进/快退 · 左半屏竖拖：亮度 · 右半屏竖拖：音量
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.controller});

  final PlayerController controller;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  final FocusNode _focusNode = FocusNode();
  Timer? _hideTimer;
  Timer? _hudTimer;
  StreamSubscription<String>? _noticeSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<VideoParams>? _videoParamsSub;

  bool _controlsVisible = true;
  bool _controlsHovered = false;
  bool _dragging = false;
  bool _immersive = false;
  bool _showStats = false;
  bool _showLyrics = true;
  bool _portraitLocked = false;
  Offset? _doubleTapPos;
  double? _seekingMs;

  // HUD
  String? _hudText;
  IconData _hudIcon = Icons.info_outline_rounded;

  // 手势状态
  _PanMode _panMode = _PanMode.none;
  Offset? _panStart;
  Duration _panStartPosition = Duration.zero;
  Duration? _panTarget;
  double _panStartVolume = 100;
  double? _panStartBrightness;

  // 长按倍速
  bool _longPressing = false;
  bool _autoPip = false;
  double _rateBeforeLongPress = 1.0;

  PlayerController get c => widget.controller;
  Player get player => c.player;

  @override
  void initState() {
    super.initState();
    _noticeSub = c.notices.listen((msg) {
      if (mounted) _toast(msg);
    });
    _playingSub = player.stream.playing.listen(_syncAutoPip);
    _syncAutoPip(player.state.playing);
    // 分辨率变化（切换媒体 / 旋转）时同步画中画比例。
    _videoParamsSub = player.stream.videoParams.listen((p) {
      if (!PipService.isSupported || !_autoPip) return;
      final rot = c.rotation % 360;
      final dw = p.dw ?? 0;
      final dh = p.dh ?? 0;
      final w = rot == 90 || rot == 270 ? dh : dw;
      final h = rot == 90 || rot == 270 ? dw : dh;
      final aspect =
          (w > 0 && h > 0) ? (w / h).clamp(1 / 2.39, 2.39).toDouble() : null;
      unawaited(PipService.setAutoPip(true, aspectRatio: aspect));
    });
    _showControls();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _noticeSub?.cancel();
    _playingSub?.cancel();
    _videoParamsSub?.cancel();
    // 离开播放页后关闭自动画中画，避免返回首页/后台时进入空白的画中画窗口。
    if (PipService.isSupported && _autoPip) {
      _autoPip = false;
      unawaited(PipService.setAutoPip(false));
    }
    _focusNode.dispose();
    if (!isDesktopPlatform && _immersive) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    if (!isDesktopPlatform && _portraitLocked) {
      SystemChrome.setPreferredOrientations(const []);
    }
    if (isDesktopPlatform && WindowService.fullScreen.value) {
      WindowService.setFullScreen(false);
    }
    // 若在长按倍速期间离开播放页，恢复原始倍速。
    if (_longPressing) {
      _longPressing = false;
      unawaited(c.setRate(_rateBeforeLongPress, persist: false));
    }
    super.dispose();
  }

  void _syncAutoPip(bool playing) {
    if (!PipService.isSupported || _autoPip == playing) return;
    _autoPip = playing;
    unawaited(PipService.setAutoPip(playing, aspectRatio: _pipAspect()));
  }

  // ---------------------------------------------------------------------------
  // 控制层显隐 / 沉浸
  // ---------------------------------------------------------------------------

  void _autoHide() {
    if (!mounted) return;
    // 鼠标停留在控制栏上或正在拖动进度时不自动隐藏，避免操作中控件消失。
    if (player.state.playing &&
        !_longPressing &&
        !_controlsHovered &&
        _seekingMs == null) {
      setState(() => _controlsVisible = false);
    }
  }

  void _showControls() {
    if (!_controlsVisible && mounted) {
      setState(() => _controlsVisible = true);
    }
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), _autoHide);
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _showControls();
    }
  }

  Future<void> _toggleImmersive() async {
    if (isDesktopPlatform) {
      await WindowService.toggleFullScreen();
      if (!mounted) return;
      setState(() => _immersive = WindowService.fullScreen.value);
    } else {
      final next = !_immersive;
      setState(() => _immersive = next);
      await SystemChrome.setEnabledSystemUIMode(
        next ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    }
    _showControls();
  }

  void _showHud(IconData icon, String text, {bool sticky = false}) {
    if (!mounted) return;
    setState(() {
      _hudIcon = icon;
      _hudText = text;
    });
    _hudTimer?.cancel();
    if (!sticky) {
      _hudTimer = Timer(const Duration(milliseconds: 1200), _hideHud);
    }
  }

  void _hideHud() {
    if (!mounted) return;
    _hudTimer?.cancel();
    if (_hudText != null) setState(() => _hudText = null);
  }

  void _hideHudSoon() {
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(milliseconds: 700), _hideHud);
  }

  // ---------------------------------------------------------------------------
  // 键盘快捷键
  // ---------------------------------------------------------------------------

  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // 文本输入（搜索框、弹窗输入框、IME 组合输入）期间不拦截空格/方向键等快捷键。
    if (_isEditingText()) return KeyEventResult.ignored;
    final key = event.logicalKey;
    // 长按产生的重复事件只允许方向键 / 字幕延迟键连续触发，其余按键只响应首次按下。
    final repeatable = key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.bracketLeft ||
        key == LogicalKeyboardKey.bracketRight;
    if (event is KeyRepeatEvent && !repeatable) return KeyEventResult.handled;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      c.togglePlay();
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      c.seekBy(const Duration(seconds: -10));
      _showHud(Icons.fast_rewind_rounded, tr('快退 10 秒'), sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.arrowRight) {
      c.seekBy(const Duration(seconds: 10));
      _showHud(Icons.fast_forward_rounded, tr('快进 10 秒'), sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _adjustVolumeWithHud(5);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _adjustVolumeWithHud(-5);
    } else if (key == LogicalKeyboardKey.keyM) {
      c.toggleMute();
    } else if (key == LogicalKeyboardKey.keyF) {
      _toggleImmersive();
    } else if (key == LogicalKeyboardKey.keyS) {
      _takeScreenshot();
    } else if (key == LogicalKeyboardKey.keyL) {
      setState(() => _showLyrics = !_showLyrics);
      _showHud(
        Icons.lyrics_rounded,
        _showLyrics ? tr('歌词已开启') : tr('歌词已关闭'),
        sticky: true,
      );
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.keyI) {
      setState(() => _showStats = !_showStats);
      _showControls();
    } else if (key == LogicalKeyboardKey.keyR) {
      _rotateWithHud();
    } else if (key == LogicalKeyboardKey.keyB) {
      c.addBookmark();
    } else if (key == LogicalKeyboardKey.bracketLeft) {
      c.setSubtitleDelayMs(c.settings.subtitleDelayMs - 100);
      _showHud(
          Icons.subtitles_rounded,
          trArgs('字幕延迟 {0}s',
              [(c.settings.subtitleDelayMs / 1000).toStringAsFixed(1)]),
          sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.bracketRight) {
      c.setSubtitleDelayMs(c.settings.subtitleDelayMs + 100);
      _showHud(
          Icons.subtitles_rounded,
          trArgs('字幕延迟 {0}s',
              [(c.settings.subtitleDelayMs / 1000).toStringAsFixed(1)]),
          sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.escape) {
      if (_immersive) {
        _toggleImmersive();
      } else {
        Navigator.of(context).maybePop();
      }
    } else {
      return KeyEventResult.ignored;
    }
    _showControls();
    return KeyEventResult.handled;
  }

  /// 调整音量并等播放器状态更新后再显示 HUD，保证百分比是调整后的真实值。
  Future<void> _adjustVolumeWithHud(double delta) async {
    await c.adjustVolume(delta);
    if (!mounted) return;
    final volume = player.state.volume.round();
    _showHud(
      delta >= 0 ? Icons.volume_up_rounded : Icons.volume_down_rounded,
      trArgs('音量 {0}%', [volume]),
      sticky: true,
    );
    _hideHudSoon();
  }

  // ---------------------------------------------------------------------------
  // 移动端手势
  // ---------------------------------------------------------------------------

  Future<void> _rotateWithHud() async {
    final deg = await c.rotateVideo();
    if (!mounted) return;
    if (_autoPip) {
      unawaited(PipService.setAutoPip(true, aspectRatio: _pipAspect()));
    }
    _showHud(Icons.rotate_right_rounded, trArgs('画面旋转至 {0}°', [deg]),
        sticky: true);
    _hideHudSoon();
  }

  void _onDoubleTap() {
    // 桌面端双击画面：切换全屏（与常见播放器一致）。
    if (isDesktopPlatform) {
      _toggleImmersive();
      return;
    }
    final size = context.size;
    final pos = _doubleTapPos;
    // 移动端双击左右两侧：快退 / 快进 10 秒；中间：播放 / 暂停。
    if (size != null && pos != null) {
      if (pos.dx < size.width * 0.35) {
        c.seekBy(const Duration(seconds: -10));
        _showHud(Icons.fast_rewind_rounded, tr('快退 10 秒'), sticky: true);
        _hideHudSoon();
        _showControls();
        return;
      }
      if (pos.dx > size.width * 0.65) {
        c.seekBy(const Duration(seconds: 10));
        _showHud(Icons.fast_forward_rounded, tr('快进 10 秒'), sticky: true);
        _hideHudSoon();
        _showControls();
        return;
      }
    }
    c.togglePlay();
    _showControls();
  }

  Future<void> _toggleOrientationLock() async {
    if (isDesktopPlatform) return;
    final next = !_portraitLocked;
    setState(() => _portraitLocked = next);
    if (next) {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
      _showHud(Icons.screen_lock_portrait_rounded, tr('已锁定竖屏'), sticky: true);
    } else {
      await SystemChrome.setPreferredOrientations(const []);
      _showHud(Icons.screen_rotation_rounded, tr('已恢复自动旋转'), sticky: true);
    }
    _hideHudSoon();
  }

  void _onPanStart(DragStartDetails details) {
    if (isDesktopPlatform) return;
    _panMode = _PanMode.none;
    _panStart = details.localPosition;
    _panStartPosition = player.state.position;
    _panTarget = null;
    _panStartVolume = player.state.volume;
    _panStartBrightness = null;
    _hideTimer?.cancel();
    // 预先读取当前亮度，供左半屏竖拖使用。
    ScreenBrightness.instance.application.then((v) {
      _panStartBrightness ??= v;
    }).catchError((_) {});
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (isDesktopPlatform || _panStart == null) return;
    final size = context.size;
    if (size == null || size.isEmpty) return;
    final delta = details.localPosition - _panStart!;

    if (_panMode == _PanMode.none) {
      if (delta.distance < 12) return;
      if (delta.dx.abs() > delta.dy.abs()) {
        _panMode = _PanMode.seek;
      } else if (delta.dx.abs() < delta.dy.abs() * 0.7) {
        _panMode = _panStart!.dx < size.width / 2
            ? _PanMode.brightness
            : _PanMode.volume;
        if (_panMode == _PanMode.brightness) {
          _panStartBrightness ??= 0.5;
        }
      } else {
        return;
      }
    }

    switch (_panMode) {
      case _PanMode.seek:
        // 横向划过整个屏幕宽度对应 120 秒。
        final seconds = (delta.dx / size.width * 120).round();
        var target = _panStartPosition + Duration(seconds: seconds);
        if (target < Duration.zero) target = Duration.zero;
        final dur = player.state.duration;
        if (dur > Duration.zero && target > dur) target = dur;
        _panTarget = target;
        _showHud(
          seconds >= 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
          '${seconds >= 0 ? tr('快进') : tr('快退')} ${formatSignedSeconds(seconds)}'
          '  ·  ${formatDuration(target)}',
          sticky: true,
        );
      case _PanMode.volume:
        final newVolume =
            (_panStartVolume - delta.dy / size.height * 100).clamp(0.0, 100.0);
        c.setVolume(newVolume);
        _showHud(
          newVolume <= 0
              ? Icons.volume_off_rounded
              : (newVolume < 50
                  ? Icons.volume_down_rounded
                  : Icons.volume_up_rounded),
          trArgs('音量 {0}%', [newVolume.round()]),
          sticky: true,
        );
      case _PanMode.brightness:
        final newBrightness =
            ((_panStartBrightness ?? 0.5) - delta.dy / size.height)
                .clamp(0.05, 1.0);
        ScreenBrightness.instance
            .setApplicationScreenBrightness(newBrightness)
            .catchError((_) {});
        _showHud(
          newBrightness < 0.4
              ? Icons.brightness_low_rounded
              : Icons.brightness_high_rounded,
          trArgs('亮度 {0}%', [(newBrightness * 100).round()]),
          sticky: true,
        );
      case _PanMode.none:
        break;
    }
  }

  void _onPanEnd(DragEndDetails details) {
    if (!isDesktopPlatform && _panMode == _PanMode.seek && _panTarget != null) {
      c.seekTo(_panTarget!);
    }
    _resetPan();
    _hideHudSoon();
    _showControls();
  }

  void _onPanCancel() {
    _resetPan();
    _hideHudSoon();
  }

  void _resetPan() {
    _panMode = _PanMode.none;
    _panStart = null;
    _panTarget = null;
  }

  void _onLongPressStart(LongPressStartDetails details) {
    if (_longPressing) return;
    _longPressing = true;
    _rateBeforeLongPress = player.state.rate;
    // 临时 2× 加速不写入持久设置，退出应用后仍保持用户原本的倍速。
    c.setRate(2.0, persist: false);
    _showHud(Icons.fast_forward_rounded, tr('2.0x 倍速中（松手恢复）'), sticky: true);
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (!_longPressing) return;
    _longPressing = false;
    c.setRate(_rateBeforeLongPress, persist: false);
    _hideHudSoon();
    _showControls();
  }

  void _onLongPressCancel() {
    if (!_longPressing) return;
    _longPressing = false;
    c.setRate(_rateBeforeLongPress, persist: false);
    _hideHudSoon();
  }

  // ---------------------------------------------------------------------------
  // 截图
  // ---------------------------------------------------------------------------

  Future<void> _takeScreenshot() async {
    final List<int>? bytes;
    try {
      bytes = await c.screenshot();
    } catch (_) {
      if (mounted) _toast(tr('当前画面无法截图（需要正在播放视频）'));
      return;
    }
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _toast(tr('当前画面无法截图（需要正在播放视频）'));
      return;
    }
    final name = 'storm_${DateTime.now().millisecondsSinceEpoch}.png';
    // Android：优先写入系统相册（MediaStore），其它平台或失败时回退到本地文件。
    if (Platform.isAndroid) {
      final saved = await DevicePicker.saveImageToGallery(
        bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
        name: name,
      );
      if (!mounted) return;
      if (saved != null) {
        _toast(
          trArgs('截图已保存到相册：{0}', [saved]),
          actionLabel: tr('复制路径'),
          onAction: () => _copyText(saved),
        );
        return;
      }
    }
    try {
      final dir = await _picturesDirectory();
      await dir.create(recursive: true);
      final sep = Platform.pathSeparator;
      final file = File('${dir.path}$sep$name');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      _toast(
        trArgs('截图已保存：{0}', [file.path]),
        actionLabel: tr('复制路径'),
        onAction: () => _copyText(file.path),
      );
    } catch (e) {
      if (mounted) _toast(trArgs('截图保存失败：{0}', [e]));
    }
  }

  Future<void> _copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) _toast(tr('已复制到剪贴板'));
  }

  Future<Directory> _picturesDirectory() async {
    // Android：系统 Pictures 目录需要 MediaStore 或存储权限，这里落到应用专属外部目录，
    // 无需任何额外权限且卸载前一直可访问。
    if (Platform.isAndroid) {
      try {
        final dir = await getExternalStorageDirectory();
        if (dir != null) return Directory('${dir.path}/Pictures');
      } catch (_) {}
      return Directory.systemTemp;
    }
    final env = Platform.environment;
    final home = env['USERPROFILE'] ?? env['HOME'];
    if (home != null && home.isNotEmpty) {
      return Directory('$home${Platform.pathSeparator}Pictures');
    }
    return Directory.systemTemp;
  }

  void _toast(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    final palette = StormPalette.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: palette.surfaceAlt,
          duration: Duration(seconds: actionLabel == null ? 2 : 4),
          action: actionLabel == null
              ? null
              : SnackBarAction(
                  label: actionLabel, onPressed: onAction ?? () {}),
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // 弹窗：字幕 / 音轨 / 画面设置 / 播放列表
  // ---------------------------------------------------------------------------

  Future<void> _showTracks({required bool subtitle}) async {
    final result = await showModalBottomSheet<TrackSheetResult>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => TrackSheet(controller: c, subtitle: subtitle),
    );
    if (!mounted || result == null) return;
    switch (result) {
      case TrackSheetResult.pickSubtitle:
        await _pickSubtitle();
      case TrackSheetResult.openDisplaySettings:
        await _showDisplaySettings(initialTab: 2);
    }
  }

  Future<void> _showDisplaySettings({int initialTab = 0}) async {
    final screenH = MediaQuery.sizeOf(context).height;
    final result = await showModalBottomSheet<DisplaySheetResult>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SizedBox(
          height: math.min(580, screenH * 0.8),
          child: VideoSettingsSheet(controller: c, initialTab: initialTab),
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (result == DisplaySheetResult.pickSubtitle) {
      await _pickSubtitle();
    } else if (result == DisplaySheetResult.pickSecondarySubtitle) {
      await _pickSubtitle(secondary: true);
    }
  }

  Future<void> _pickSubtitle({bool secondary = false}) async {
    String? path;
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        type: FileType.custom,
        allowedExtensions: kSubtitleExtensions.toList(),
      );
      final files = result?.files ?? const [];
      if (files.isNotEmpty) path = files.first.path;
    } catch (_) {
      if (mounted) _toast(tr('外挂字幕加载失败'));
      return;
    }
    if (path == null) return;
    final loaded = await c.loadExternalSubtitle(path, secondary: secondary);
    if (!mounted || !loaded) return;
    _toast(
      secondary
          ? trArgs('已加载第二字幕：{0}', [displayNameOf(path)])
          : trArgs('已加载字幕：{0}', [displayNameOf(path)]),
    );
  }

  Future<void> _showRateSheet() async {
    final current = player.state.rate;
    final picked = await showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) {
        final palette = StormPalette.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding:
                      const EdgeInsetsDirectional.only(start: 6, bottom: 10),
                  child: Text(
                    tr('播放速度'),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in kPlaybackRates)
                      ChoiceChip(
                        label: Text('${formatRate(r)}x'),
                        selected: (r - current).abs() < 0.01,
                        onSelected: (_) => Navigator.of(ctx).pop(r),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (picked != null) await c.setRate(picked);
  }

  Future<void> _showChaptersBookmarks() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) {
        final palette = StormPalette.of(ctx);
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.62,
          child: StreamBuilder<Duration>(
            stream: player.stream.position,
            initialData: player.state.position,
            builder: (context, posSnap) {
              // 用播放进度流单独驱动高亮更新：播放中章节高亮实时跟随。
              final posMs =
                  (posSnap.data ?? player.state.position).inMilliseconds;
              return AnimatedBuilder(
                animation: c,
                builder: (context, _) {
                  final chapters = c.chapters;
                  final bookmarks = c.bookmarksForCurrent;
                  final currentChapter = chapterIndexAt(chapters, posMs);
                  return ListView(
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 20),
                    children: [
                      Row(
                        children: [
                          Icon(Icons.list_alt_rounded,
                              size: 20, color: palette.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr('章节与书签'),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              await c.addBookmark();
                            },
                            icon: const Icon(Icons.bookmark_add_outlined,
                                size: 18),
                            label: Text(tr('添加书签')),
                          ),
                        ],
                      ),
                      Divider(height: 1, color: palette.divider),
                      if (chapters.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Text(
                            tr('当前媒体没有内嵌章节信息'),
                            style: TextStyle(
                                color: palette.textSecondary, fontSize: 12),
                          ),
                        )
                      else
                        for (var i = 0; i < chapters.length; i++)
                          ListTile(
                            dense: true,
                            selected: i == currentChapter,
                            leading: Icon(
                              i == currentChapter
                                  ? Icons.play_circle_fill_rounded
                                  : Icons.circle_outlined,
                              size: 20,
                              color: i == currentChapter
                                  ? palette.accent
                                  : palette.textSecondary,
                            ),
                            title: Text(
                              _chapterTitle(chapters[i]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: i == currentChapter
                                    ? palette.accent
                                    : palette.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                            trailing: Text(
                              formatDuration(
                                  Duration(milliseconds: chapters[i].startMs)),
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            onTap: () {
                              c.seekToChapter(i);
                              Navigator.of(ctx).pop();
                            },
                          ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.bookmark_rounded,
                              size: 18, color: palette.accent),
                          const SizedBox(width: 8),
                          Text(
                            trArgs('书签（{0}）', [bookmarks.length]),
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      if (bookmarks.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            tr('还没有书签。播放到想记住的位置时，点击「添加书签」（桌面端快捷键 B）。'),
                            style: TextStyle(
                                color: palette.textSecondary, fontSize: 12),
                          ),
                        )
                      else
                        for (var i = 0; i < bookmarks.length; i++)
                          ListTile(
                            dense: true,
                            leading: Icon(Icons.bookmark_rounded,
                                size: 18, color: palette.accentAlt),
                            title: Text(
                              formatDuration(
                                Duration(milliseconds: bookmarks[i].positionMs),
                              ),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: bookmarks[i].note.isEmpty
                                ? null
                                : Text(
                                    bookmarks[i].note,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            trailing: IconButton(
                              tooltip: tr('删除书签'),
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.close_rounded,
                                  size: 18, color: palette.textSecondary),
                              onPressed: () => c.removeBookmarkAt(i),
                            ),
                            onTap: () {
                              c.seekToBookmark(i);
                              Navigator.of(ctx).pop();
                            },
                          ),
                    ],
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Future<List<String>> _pickFilePaths() async {
    if (DevicePicker.isSupported) {
      // Android 走 SAF，直接拿到 content:// URI，不复制大文件到缓存。
      return DevicePicker.pickFiles(multiple: true);
    }
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.any,
    );
    return result?.files.map((f) => f.path).whereType<String>().toList() ??
        const <String>[];
  }

  Future<void> _addFiles() async {
    final paths = await _pickFilePaths();
    if (paths.isEmpty) return;
    await c.addPaths(paths);
    if (!mounted) return;
    _toast(trArgs('已添加 {0} 个文件到播放列表', [paths.length]));
  }

  /// 播放页空状态下的「打开文件」：选中后直接作为新播放列表开始播放。
  Future<void> _openFiles() async {
    final paths = await _pickFilePaths();
    if (paths.isEmpty) return;
    await c.openPaths(paths);
  }

  /// 内嵌章节标题原样显示，仅空标题时给出本地化占位，避免片名/标题恰好命中字典键被误翻译。
  String _chapterTitle(Chapter chapter) {
    final raw = chapter.title.trim();
    return raw.isEmpty ? tr('未命名章节') : raw;
  }

  /// 桌面拖拽到播放页：媒体文件追加到列表并开始播放，字幕文件加载到当前媒体。
  Future<void> _onDropFiles(DropDoneDetails detail) async {
    final paths = detail.files.map((f) => f.path).toList();
    if (paths.isEmpty) return;
    final dropped = await resolveDroppedPaths(paths);
    if (!mounted) return;
    final wasEmpty = !c.hasMedia;
    if (dropped.media.isNotEmpty) {
      if (wasEmpty) {
        await c.openPaths(dropped.media);
      } else {
        await c.addPaths(dropped.media);
        if (!mounted) return;
        _toast(trArgs('已添加 {0} 个文件到播放列表', [dropped.media.length]));
      }
    }
    for (final playlist in dropped.playlists) {
      final count = await c.importM3uSource(playlist);
      if (!mounted) return;
      if (count > 0) {
        _toast(trArgs('已从 M3U 导入 {0} 个条目', [count]));
      }
    }
    if (!mounted) return;
    // 字幕只有在“仅拖入字幕”或“刚用拖入的媒体从空列表开始播放”时才自动加载；
    // 若媒体只是追加到已有列表，当前正在播放的是另一部片，不能把字幕错挂到它上面。
    final subtitleTargetsDroppedMedia = dropped.media.isNotEmpty && wasEmpty;
    final subtitleOnlyForCurrent = dropped.media.isEmpty && c.hasMedia;
    if (dropped.subtitles.isNotEmpty &&
        c.hasMedia &&
        (subtitleTargetsDroppedMedia || subtitleOnlyForCurrent)) {
      final loaded = await c.loadExternalSubtitle(dropped.subtitles.first,
          secondary: false);
      if (loaded && mounted) {
        _toast(trArgs('已加载字幕：{0}', [displayNameOf(dropped.subtitles.first)]));
      }
    } else if (dropped.media.isEmpty &&
        dropped.subtitles.isNotEmpty &&
        !c.hasMedia &&
        mounted) {
      _toast(tr('没有找到可播放的媒体文件'));
    }
    if (dropped.isEmpty && mounted) {
      _toast(tr('不支持的文件类型'));
    }
  }

  Future<void> _showPlaylistSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) {
        final palette = StormPalette.of(ctx);
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.62,
          child: AnimatedBuilder(
            animation: c,
            builder: (context, _) {
              final count = c.medias.length;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 8),
                    child: Row(
                      children: [
                        Icon(Icons.queue_music_rounded,
                            size: 20, color: palette.accent),
                        const SizedBox(width: 8),
                        Text(
                          trArgs('播放列表（{0}）', [count]),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _addFiles();
                          },
                          icon: const Icon(Icons.playlist_add, size: 18),
                          label: Text(tr('添加')),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: palette.divider),
                  Expanded(
                    child: ListView.builder(
                      itemCount: count,
                      itemBuilder: (context, index) {
                        final path = c.pathAt(index);
                        final current = index == c.currentIndex;
                        return ListTile(
                          dense: true,
                          selected: current,
                          leading: Icon(
                            current
                                ? Icons.graphic_eq_rounded
                                : Icons.play_arrow_outlined,
                            color: current
                                ? palette.accent
                                : palette.textSecondary,
                            size: 20,
                          ),
                          title: Text(
                            c.displayNameFor(path),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: current
                                  ? palette.accent
                                  : palette.textPrimary,
                              fontSize: 13,
                              fontWeight:
                                  current ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: tr('移除'),
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close_rounded,
                                size: 18, color: palette.textSecondary),
                            onPressed: () => c.removeAt(index),
                          ),
                          onTap: () {
                            c.jumpTo(index);
                            Navigator.of(ctx).pop();
                          },
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 画中画 / 迷你模式 / 收藏
  // ---------------------------------------------------------------------------

  Future<void> _enterPip() async {
    final ok = await PipService.enterPip(aspectRatio: _pipAspect());
    if (!mounted) return;
    if (!ok) _toast(tr('当前设备不支持画中画'));
  }

  /// 按当前视频分辨率与旋转角度计算画中画宽高比（宽/高）；未知时返回 null。
  double? _pipAspect() {
    final w = player.state.width ?? 0;
    final h = player.state.height ?? 0;
    if (w <= 0 || h <= 0) return null;
    var ratio = w / h;
    final rot = c.rotation % 360;
    if (rot == 90 || rot == 270) ratio = 1 / ratio;
    return ratio.clamp(1 / 2.39, 2.39).toDouble();
  }

  Future<void> _enterMini() async {
    // 先退出播放页（避免两个 Video 同时挂载到同一个 VideoController），再进入迷你模式。
    Navigator.of(context).popUntil((route) => route.isFirst);
    await WindowService.setMiniMode(true);
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final palette = StormPalette.of(context);
        final s = c.settings;
        if (!c.hasMedia) {
          return _wrapDropTarget(
            Scaffold(
              backgroundColor: Colors.black,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  _buildEmptyPlayer(palette),
                  if (isDesktopPlatform && _dragging) ...[
                    _buildDropOverlay(palette),
                  ],
                ],
              ),
            ),
          );
        }
        return Scaffold(
          backgroundColor: Colors.black,
          body: Focus(
            focusNode: _focusNode,
            autofocus: true,
            onKeyEvent: _onKeyEvent,
            child: MouseRegion(
              cursor: isDesktopPlatform && !_controlsVisible
                  ? SystemMouseCursors.none
                  : SystemMouseCursors.basic,
              onHover: (_) => _showControls(),
              child: _wrapDropTarget(
                Stack(
                  fit: StackFit.expand,
                  children: [
                    // 1. 视频画面（media_kit_video 硬件加速渲染）
                    Video(
                      controller: c.videoController,
                      controls: NoVideoControls,
                      fit: BoxFit.contain,
                      subtitleViewConfiguration: SubtitleViewConfiguration(
                        style: TextStyle(
                          height: 1.35,
                          fontSize: s.subtitleFontSize,
                          color: _subtitleColor(s.subtitleColor),
                          fontWeight: s.subtitleBold
                              ? FontWeight.w700
                              : FontWeight.w500,
                          backgroundColor: const Color(0x99000000),
                        ),
                        textAlign: TextAlign.center,
                        padding: EdgeInsets.fromLTRB(
                          24,
                          24,
                          24,
                          math.max(24, s.subtitleBottom),
                        ),
                      ),
                    ),

                    // 2. 手势层
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggleControls,
                      onDoubleTapDown: (details) =>
                          _doubleTapPos = details.localPosition,
                      onDoubleTap: _onDoubleTap,
                      onLongPressStart: _onLongPressStart,
                      onLongPressEnd: _onLongPressEnd,
                      onLongPressCancel: _onLongPressCancel,
                      onPanStart: _onPanStart,
                      onPanUpdate: _onPanUpdate,
                      onPanEnd: _onPanEnd,
                      onPanCancel: _onPanCancel,
                    ),

                    // 3. 缓冲指示
                    StreamBuilder<bool>(
                      stream: player.stream.buffering,
                      initialData: player.state.buffering,
                      builder: (context, snapshot) {
                        if (snapshot.data != true) {
                          return const SizedBox.shrink();
                        }
                        return Center(
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: palette.accent,
                            ),
                          ),
                        );
                      },
                    ),

                    // 4. 手势 HUD
                    IgnorePointer(
                      child: Center(
                        child: AnimatedOpacity(
                          opacity: _hudText == null ? 0 : 1,
                          duration: const Duration(milliseconds: 120),
                          child: _hudText == null
                              ? const SizedBox.shrink()
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xD9111826),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          palette.accent.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(_hudIcon,
                                          color: palette.accent, size: 22),
                                      const SizedBox(width: 10),
                                      Text(
                                        _hudText!,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                      ),
                    ),

                    // 5. 错误提示
                    _buildErrorBanner(),

                    // 5.1 歌词（LRC 侧边歌词）
                    if (_showLyrics && c.hasLyrics)
                      _buildLyricsOverlay(palette),

                    // 5.2 统计 / 诊断 OSD
                    if (_showStats) _buildStatsOsd(palette),

                    // 6. 控制层
                    IgnorePointer(
                      ignoring: !_controlsVisible,
                      child: AnimatedOpacity(
                        opacity: _controlsVisible ? 1 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: MouseRegion(
                          // 鼠标停留在控制层上时暂停自动隐藏。
                          onEnter: (_) {
                            _controlsHovered = true;
                            _hideTimer?.cancel();
                          },
                          onExit: (_) {
                            _controlsHovered = false;
                            if (_controlsVisible) _showControls();
                          },
                          child: GestureDetector(
                            // 点击控制层空白区域也能收起 / 展开控制栏。
                            behavior: HitTestBehavior.translucent,
                            onTap: _toggleControls,
                            child: Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x99000000),
                                    Color(0x00000000),
                                    Color(0x00000000),
                                    Color(0xCC000000),
                                  ],
                                  stops: [0.0, 0.22, 0.68, 1.0],
                                ),
                              ),
                              child: SafeArea(
                                child: Column(
                                  children: [
                                    _buildTopBar(palette),
                                    Expanded(
                                      child: Center(
                                        child: _buildCenterPlayButton(palette),
                                      ),
                                    ),
                                    _buildBottomBar(palette),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 7. 桌面拖拽遮罩
                    if (isDesktopPlatform && _dragging)
                      _buildDropOverlay(palette),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 桌面端：播放页内接收文件拖拽（媒体文件入列播放，字幕文件直接加载）。
  Widget _wrapDropTarget(Widget child) {
    if (!isDesktopPlatform) return child;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (detail) {
        if (mounted) setState(() => _dragging = false);
        _onDropFiles(detail);
      },
      child: child,
    );
  }

  Widget _buildDropOverlay(StormPalette palette) {
    return IgnorePointer(
      child: Container(
        color: const Color(0xAA000000),
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xE6111826),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.accent.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.file_download_outlined, color: palette.accent),
              const SizedBox(width: 10),
              Text(
                tr('释放以打开媒体或加载字幕'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 播放页空状态：没有可播放媒体时提供「打开文件 / 返回」，避免黑屏无引导。
  Widget _buildEmptyPlayer(StormPalette palette) {
    return SafeArea(
      child: Stack(
        children: [
          PositionedDirectional(
            start: 4,
            top: 4,
            child: _OverlayIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: tr('返回'),
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.ondemand_video_rounded,
                    size: 56,
                    color: Colors.white24,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr('当前没有正在播放的媒体'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr('打开本地视频或音乐文件，或返回首页从播放列表继续'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _openFiles,
                        icon: const Icon(Icons.folder_open_rounded, size: 18),
                        label: Text(tr('打开文件')),
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.accent,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 48),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: Text(tr('返回')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                          minimumSize: const Size(48, 48),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _subtitleColor(String hex) {
    try {
      return Color(int.parse('FF$hex', radix: 16));
    } catch (_) {
      return Colors.white;
    }
  }

  Widget _buildLyricsOverlay(StormPalette palette) {
    return PositionedDirectional(
      end: 16,
      bottom: 132,
      child: IgnorePointer(
        // 歌词层只跟随歌词行变化（lyricRevision）重建，不跟随整页或进度高频刷新。
        child: ValueListenableBuilder<int>(
          valueListenable: c.lyricRevision,
          builder: (context, _, __) {
            final lines = c.lyrics;
            final idx = c.lyricIndex;
            if (lines.isEmpty) return const SizedBox.shrink();
            final prev = idx > 0 ? lines[idx - 1].text : '';
            final cur = idx >= 0 ? lines[idx].text : lines.first.text;
            final next =
                idx >= 0 && idx + 1 < lines.length ? lines[idx + 1].text : '';
            return Container(
              constraints: const BoxConstraints(maxWidth: 340),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: palette.accent.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (prev.isNotEmpty)
                    Text(
                      prev,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    cur,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: palette.accentAlt,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (next.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      next,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildStatsOsd(StormPalette palette) {
    return PositionedDirectional(
      start: 12,
      top: 64,
      child: IgnorePointer(
        child: StreamBuilder<Duration>(
          stream: player.stream.position,
          initialData: player.state.position,
          builder: (context, posSnap) {
            final s = c.settings;
            final w = player.state.width ?? 0;
            final h = player.state.height ?? 0;
            final pos = posSnap.data ?? player.state.position;
            final dur = player.state.duration;
            final stat = c.statFor(c.currentPath);
            final chapterIdx = chapterIndexAt(c.chapters, pos.inMilliseconds);
            final lines = <String>[
              trArgs('分辨率: {0}', [w > 0 && h > 0 ? '${w}x$h' : '—']),
              trArgs(
                  '进度: {0} / {1}', [formatDuration(pos), formatDuration(dur)]),
              trArgs('倍速: {0}x · 音量: {1}%', [
                formatRate(player.state.rate),
                player.state.volume.round(),
              ]),
              trArgs('解码: {0}', [c.engineDescription]),
              trArgs('比例: {0} · 旋转: {1}° · 色调映射: {2}',
                  [s.aspectMode, c.rotation, s.toneMapping]),
              trArgs('字幕: {0}{1} · EQ: {2}', [
                s.subtitleEncoding,
                s.secondarySubtitle ? ' · ${tr('双语')}' : '',
                s.eqPreset,
              ]),
              if (chapterIdx >= 0)
                trArgs('章节: {0}', [_chapterTitle(c.chapters[chapterIdx])]),
              if (stat != null)
                trArgs('统计: 播放 {0} 次 · 累计 {1}', [
                  stat.playCount,
                  formatDuration(Duration(milliseconds: stat.watchedMs)),
                ]),
            ];
            return Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xCC000000),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: palette.accent.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Text(
                        line,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildErrorBanner() {
    final err = c.error;
    if (err == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 56, left: 20, right: 20),
          child: Material(
            color: const Color(0xE6B3261E),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline,
                      color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      err,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                  if (c.hasMedia)
                    IconButton(
                      tooltip: tr('重试播放当前文件'),
                      icon: const Icon(Icons.replay_rounded,
                          color: Colors.white, size: 18),
                      onPressed: c.retryCurrent,
                    ),
                  IconButton(
                    icon:
                        const Icon(Icons.close, color: Colors.white, size: 18),
                    onPressed: c.clearError,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(StormPalette palette) {
    final title = c.hasMedia ? c.displayNameFor(c.currentPath) : tr('未在播放');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          _OverlayIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: tr('返回（Esc）'),
            onTap: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                StreamBuilder<Track>(
                  stream: player.stream.track,
                  initialData: player.state.track,
                  builder: (context, snapshot) {
                    final track =
                        (snapshot.data ?? player.state.track).subtitle;
                    if (track.id == 'auto' || track.id == 'no') {
                      return const SizedBox.shrink();
                    }
                    final label = [track.title, track.language]
                        .whereType<String>()
                        .where((e) => e.trim().isNotEmpty)
                        .join(' · ');
                    return Text(
                      trArgs('字幕：{0}',
                          [label.isEmpty ? track.codec ?? track.id : label]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.accentAlt,
                        fontSize: 11,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (isDesktopPlatform) ...[
            _OverlayIconButton(
              icon: Icons.tune_rounded,
              tooltip: tr('画面与字幕'),
              onTap: () => _showDisplaySettings(),
            ),
            _OverlayIconButton(
              icon: Icons.photo_camera_outlined,
              tooltip: tr('截图（S）'),
              onTap: _takeScreenshot,
            ),
            ValueListenableBuilder<bool>(
              valueListenable: WindowService.pinned,
              builder: (context, pinned, _) => _OverlayIconButton(
                icon: pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                tooltip: pinned ? tr('取消置顶') : tr('窗口置顶'),
                active: pinned,
                onTap: WindowService.toggleAlwaysOnTop,
              ),
            ),
            _OverlayIconButton(
              icon: Icons.picture_in_picture_alt_rounded,
              tooltip: tr('迷你模式'),
              onTap: _enterMini,
            ),
          ],
          _OverlayIconButton(
            icon: Icons.subtitles_outlined,
            tooltip: tr('字幕'),
            onTap: () => _showTracks(subtitle: true),
          ),
          _OverlayIconButton(
            icon: Icons.audiotrack_rounded,
            tooltip: tr('音轨'),
            onTap: () => _showTracks(subtitle: false),
          ),
          if (isDesktopPlatform) ...[
            _OverlayIconButton(
              icon: Icons.list_alt_rounded,
              tooltip: tr('章节与书签（B 添加书签）'),
              onTap: _showChaptersBookmarks,
            ),
            _OverlayIconButton(
              icon: Icons.insights_rounded,
              tooltip: tr('播放统计 OSD（I）'),
              active: _showStats,
              onTap: () => setState(() => _showStats = !_showStats),
            ),
            _OverlayIconButton(
              icon: Icons.rotate_right_rounded,
              tooltip: tr('旋转画面（R）'),
              onTap: _rotateWithHud,
            ),
          ] else
            PopupMenuButton<String>(
              tooltip: tr('更多'),
              icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
              onSelected: (value) {
                switch (value) {
                  case 'display':
                    _showDisplaySettings();
                  case 'pip':
                    _enterPip();
                  case 'favorite':
                    c.toggleFavorite(c.currentPath);
                  case 'rotate':
                    _rotateWithHud();
                  case 'chapters':
                    _showChaptersBookmarks();
                  case 'stats':
                    setState(() => _showStats = !_showStats);
                  case 'lyrics':
                    setState(() => _showLyrics = !_showLyrics);
                  case 'orientation':
                    _toggleOrientationLock();
                  case 'rate':
                    _showRateSheet();
                }
              },
              itemBuilder: (ctx) => [
                PopupMenuItem(value: 'display', child: Text(tr('画面与字幕'))),
                if (PipService.isSupported)
                  PopupMenuItem(value: 'pip', child: Text(tr('画中画'))),
                PopupMenuItem(
                  value: 'favorite',
                  child: Text(
                    c.isFavorite(c.currentPath) ? tr('取消收藏') : tr('收藏'),
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'rotate', child: Text(tr('旋转画面 90°'))),
                PopupMenuItem(value: 'chapters', child: Text(tr('章节与书签'))),
                PopupMenuItem(value: 'stats', child: Text(tr('播放统计信息'))),
                PopupMenuItem(value: 'lyrics', child: Text(tr('显示 / 隐藏歌词'))),
                PopupMenuItem(
                    value: 'orientation', child: Text(tr('锁定 / 解锁屏幕方向'))),
                PopupMenuItem(value: 'rate', child: Text(tr('选择播放速度'))),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCenterPlayButton(StormPalette palette) {
    return StreamBuilder<bool>(
      stream: player.stream.playing,
      initialData: player.state.playing,
      builder: (context, snapshot) {
        final playing = snapshot.data ?? false;
        if (playing) return const SizedBox.shrink();
        return _CenterPlayButton(
          palette: palette,
          onTap: () {
            c.togglePlay();
            _showControls();
          },
        );
      },
    );
  }

  Widget _buildBottomBar(StormPalette palette) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 0, 10, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSeekRow(palette),
          _buildButtonRow(palette),
        ],
      ),
    );
  }

  Widget _buildSeekRow(StormPalette palette) {
    return StreamBuilder<Duration>(
      stream: player.stream.position,
      initialData: player.state.position,
      builder: (context, posSnap) {
        final position = posSnap.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: player.stream.duration,
          initialData: player.state.duration,
          builder: (context, durSnap) {
            final duration = durSnap.data ?? Duration.zero;
            final maxMs = duration.inMilliseconds <= 0
                ? 1.0
                : duration.inMilliseconds.toDouble();
            final currentMs = (_seekingMs ?? position.inMilliseconds.toDouble())
                .clamp(0.0, maxMs)
                .toDouble();
            return Row(
              children: [
                SizedBox(
                  width: 58,
                  child: Text(
                    formatDuration(Duration(milliseconds: currentMs.round())),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  child: Semantics(
                    slider: true,
                    label: tr('播放进度'),
                    value:
                        '${formatDuration(Duration(milliseconds: currentMs.round()))} / '
                        '${formatDuration(duration)}',
                    child: SizedBox(
                      height: 44,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 16,
                          ),
                          activeTrackColor: palette.accent,
                          inactiveTrackColor: Colors.white24,
                          thumbColor: Colors.white,
                          overlayColor: palette.accent.withValues(alpha: 0.2),
                        ),
                        child: Slider(
                          min: 0,
                          max: maxMs,
                          value: currentMs,
                          onChanged: (v) {
                            setState(() => _seekingMs = v);
                            _showControls();
                          },
                          onChangeEnd: (v) {
                            setState(() => _seekingMs = null);
                            c.seekTo(Duration(milliseconds: v.round()));
                            _showControls();
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 58,
                  child: Text(
                    formatDuration(duration),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildButtonRow(StormPalette palette) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      runSpacing: 4,
      children: [
        _OverlayIconButton(
          icon: Icons.skip_previous_rounded,
          tooltip: tr('上一个'),
          iconSize: 26,
          onTap: () {
            player.previous();
            _showControls();
          },
        ),
        StreamBuilder<bool>(
          stream: player.stream.playing,
          initialData: player.state.playing,
          builder: (context, snapshot) {
            final playing = snapshot.data ?? false;
            return _BigPlayButton(
              palette: palette,
              playing: playing,
              onTap: () {
                c.togglePlay();
                _showControls();
              },
            );
          },
        ),
        _OverlayIconButton(
          icon: Icons.skip_next_rounded,
          tooltip: tr('下一个'),
          iconSize: 26,
          onTap: () {
            player.next();
            _showControls();
          },
        ),
        // 循环模式
        StreamBuilder<PlaylistMode>(
          stream: player.stream.playlistMode,
          initialData: player.state.playlistMode,
          builder: (context, snapshot) {
            final mode = snapshot.data ?? PlaylistMode.none;
            final (icon, tip) = switch (mode) {
              PlaylistMode.none => (
                  Icons.format_list_bulleted_rounded,
                  tr('顺序播放（点击切换）'),
                ),
              PlaylistMode.loop => (Icons.repeat_rounded, tr('列表循环')),
              PlaylistMode.single => (Icons.repeat_one_rounded, tr('单曲循环')),
            };
            return _OverlayIconButton(
              icon: icon,
              tooltip: tip,
              onTap: () {
                c.cyclePlaylistMode();
                _showControls();
              },
            );
          },
        ),
        // 倍速
        StreamBuilder<double>(
          stream: player.stream.rate,
          initialData: player.state.rate,
          builder: (context, snapshot) {
            final rate = snapshot.data ?? 1.0;
            return Tooltip(
              message: tr('倍速播放（0.25x–4.0x）'),
              child: TextButton(
                onPressed: () {
                  _showRateSheet();
                  _showControls();
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  '${formatRate(rate)}x',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          },
        ),
        if (isDesktopPlatform) _buildVolumeControl(),
        _OverlayIconButton(
          icon: Icons.playlist_play_rounded,
          tooltip: tr('播放列表'),
          onTap: _showPlaylistSheet,
        ),
        ValueListenableBuilder<bool>(
          valueListenable: WindowService.fullScreen,
          builder: (context, full, _) {
            final active = isDesktopPlatform ? full : _immersive;
            return _OverlayIconButton(
              icon: active
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              tooltip: active ? tr('退出全屏（F）') : tr('全屏（F）'),
              onTap: _toggleImmersive,
            );
          },
        ),
      ],
    );
  }

  Widget _buildVolumeControl() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StreamBuilder<double>(
          stream: player.stream.volume,
          initialData: player.state.volume,
          builder: (context, snapshot) {
            final volume = snapshot.data ?? 100.0;
            return _OverlayIconButton(
              icon: volume <= 0
                  ? Icons.volume_off_rounded
                  : (volume < 50
                      ? Icons.volume_down_rounded
                      : Icons.volume_up_rounded),
              tooltip: tr('静音（M）'),
              onTap: () {
                c.toggleMute();
                _showControls();
              },
            );
          },
        ),
        SizedBox(
          width: 104,
          child: StreamBuilder<double>(
            stream: player.stream.volume,
            initialData: player.state.volume,
            builder: (context, snapshot) {
              final volume =
                  (snapshot.data ?? 100.0).clamp(0.0, 100.0).toDouble();
              return SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 5,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 10,
                  ),
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: Colors.white,
                ),
                child: Slider(
                  min: 0,
                  max: 100,
                  value: volume,
                  onChanged: (v) {
                    c.setVolume(v);
                    _showControls();
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// 小组件
// -----------------------------------------------------------------------------

class _OverlayIconButton extends StatelessWidget {
  const _OverlayIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconSize = 22,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double iconSize;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = StormPalette.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        waitDuration: const Duration(milliseconds: 500),
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(
              icon,
              size: iconSize,
              color: active ? palette.accent : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _BigPlayButton extends StatelessWidget {
  const _BigPlayButton({
    required this.palette,
    required this.playing,
    required this.onTap,
  });

  final StormPalette palette;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = playing ? tr('暂停（空格）') : tr('播放（空格）');
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: palette.brandGradient,
              ),
              boxShadow: [
                BoxShadow(
                  color: palette.accent.withValues(alpha: 0.45),
                  blurRadius: 14,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
        ),
      ),
    );
  }
}

class _CenterPlayButton extends StatelessWidget {
  const _CenterPlayButton({required this.palette, required this.onTap});

  final StormPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: palette.accent.withValues(alpha: 0.7),
              width: 1.5,
            ),
          ),
          child: const Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: 54,
          ),
        ),
      ),
    );
  }
}
