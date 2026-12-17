// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io' show Directory, File, Platform;
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../core/format.dart';
import '../core/media_formats.dart';
import '../core/pip_service.dart';
import '../core/player_controller.dart';
import '../core/theme.dart';
import '../core/window_service.dart';
import 'widgets/track_sheet.dart';
import 'widgets/video_settings_sheet.dart';

enum _PanMode { none, seek, volume, brightness }

/// 播放页：Video 渲染 + 暴风风格自定义控制层 + 手势 / 快捷键 / 画质增强 / 画中画。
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

  bool _controlsVisible = true;
  bool _immersive = false;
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
  double _rateBeforeLongPress = 1.0;

  PlayerController get c => widget.controller;
  Player get player => c.player;

  @override
  void initState() {
    super.initState();
    _noticeSub = c.notices.listen((msg) {
      if (mounted) _toast(msg);
    });
    _playingSub = player.stream.playing.listen((playing) {
      if (PipService.isSupported) PipService.setAutoPip(playing);
    });
    if (PipService.isSupported) {
      PipService.setAutoPip(player.state.playing);
    }
    _showControls();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _noticeSub?.cancel();
    _playingSub?.cancel();
    _focusNode.dispose();
    if (!isDesktopPlatform && _immersive) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    if (isDesktopPlatform && WindowService.fullScreen.value) {
      WindowService.setFullScreen(false);
    }
    // 若在长按倍速期间离开播放页，恢复原始倍速。
    if (_longPressing) {
      _longPressing = false;
      c.setRate(_rateBeforeLongPress);
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // 控制层显隐 / 沉浸
  // ---------------------------------------------------------------------------

  void _autoHide() {
    if (!mounted) return;
    if (player.state.playing && !_longPressing && _seekingMs == null) {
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

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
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
      _showHud(Icons.fast_rewind_rounded, '快退 10 秒', sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.arrowRight) {
      c.seekBy(const Duration(seconds: 10));
      _showHud(Icons.fast_forward_rounded, '快进 10 秒', sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.arrowUp) {
      c.adjustVolume(5);
      _showHud(Icons.volume_up_rounded, '音量 ${player.state.volume.round()}%',
          sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.arrowDown) {
      c.adjustVolume(-5);
      _showHud(Icons.volume_down_rounded, '音量 ${player.state.volume.round()}%',
          sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.keyM) {
      c.toggleMute();
    } else if (key == LogicalKeyboardKey.keyF) {
      _toggleImmersive();
    } else if (key == LogicalKeyboardKey.keyS) {
      _takeScreenshot();
    } else if (key == LogicalKeyboardKey.bracketLeft) {
      c.setSubtitleDelayMs(c.settings.subtitleDelayMs - 100);
      _showHud(Icons.subtitles_rounded,
          '字幕延迟 ${(c.settings.subtitleDelayMs / 1000).toStringAsFixed(1)}s',
          sticky: true);
      _hideHudSoon();
    } else if (key == LogicalKeyboardKey.bracketRight) {
      c.setSubtitleDelayMs(c.settings.subtitleDelayMs + 100);
      _showHud(Icons.subtitles_rounded,
          '字幕延迟 ${(c.settings.subtitleDelayMs / 1000).toStringAsFixed(1)}s',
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

  // ---------------------------------------------------------------------------
  // 移动端手势
  // ---------------------------------------------------------------------------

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
          seconds >= 0
              ? Icons.fast_forward_rounded
              : Icons.fast_rewind_rounded,
          '${seconds >= 0 ? '快进' : '快退'} ${formatSignedSeconds(seconds)}'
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
          '音量 ${newVolume.round()}%',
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
          '亮度 ${(newBrightness * 100).round()}%',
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
    c.setRate(2.0);
    _showHud(Icons.fast_forward_rounded, '2.0x 倍速中（松手恢复）', sticky: true);
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (!_longPressing) return;
    _longPressing = false;
    c.setRate(_rateBeforeLongPress);
    _hideHudSoon();
    _showControls();
  }

  // ---------------------------------------------------------------------------
  // 截图
  // ---------------------------------------------------------------------------

  Future<void> _takeScreenshot() async {
    final bytes = await c.screenshot();
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _toast('当前画面无法截图（需要正在播放视频）');
      return;
    }
    try {
      final dir = _picturesDirectory();
      await dir.create(recursive: true);
      final sep = Platform.pathSeparator;
      final name = 'storm_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File('${dir.path}$sep$name');
      await file.writeAsBytes(bytes, flush: true);
      _toast('截图已保存：${file.path}');
    } catch (e) {
      _toast('截图保存失败：$e');
    }
  }

  Directory _picturesDirectory() {
    final env = Platform.environment;
    final home = env['USERPROFILE'] ?? env['HOME'];
    if (home != null && home.isNotEmpty) {
      return Directory('$home${Platform.pathSeparator}Pictures');
    }
    return Directory.systemTemp;
  }

  void _toast(String message) {
    if (!mounted) return;
    final palette = StormPalette.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: palette.surfaceAlt,
          duration: const Duration(seconds: 2),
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
      builder: (ctx) => TrackSheet(controller: c, subtitle: subtitle),
    );
    if (!mounted || result == null) return;
    switch (result) {
      case TrackSheetResult.pickSubtitle:
        await _pickSubtitle();
      case TrackSheetResult.openDisplaySettings:
        await _showDisplaySettings(initialTab: 1);
    }
  }

  Future<void> _showDisplaySettings({int initialTab = 0}) async {
    final screenH = MediaQuery.sizeOf(context).height;
    final result = await showModalBottomSheet<DisplaySheetResult>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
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
    }
  }

  Future<void> _pickSubtitle() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      type: FileType.custom,
      allowedExtensions: kSubtitleExtensions.toList(),
    );
    final path = result?.files.single.path;
    if (path == null) return;
    await c.loadExternalSubtitle(path);
    if (!mounted) return;
    _toast('已加载字幕：${displayNameOf(path)}');
  }

  Future<void> _addFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.any,
    );
    final paths = result?.files
            .map((f) => f.path)
            .whereType<String>()
            .toList() ??
        const <String>[];
    if (paths.isEmpty) return;
    await c.addPaths(paths);
    if (!mounted) return;
    _toast('已添加 ${paths.length} 个文件到播放列表');
  }

  Future<void> _showPlaylistSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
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
                    padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                    child: Row(
                      children: [
                        Icon(Icons.queue_music_rounded,
                            size: 20, color: palette.accent),
                        const SizedBox(width: 8),
                        Text(
                          '播放列表（$count）',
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
                          label: const Text('添加'),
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
                            displayNameOf(path),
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
                            tooltip: '移除',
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
    final ok = await PipService.enterPip();
    if (!mounted) return;
    if (!ok) _toast('当前设备不支持画中画');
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
        return Scaffold(
          backgroundColor: Colors.black,
          body: Focus(
            focusNode: _focusNode,
            autofocus: true,
            onKeyEvent: _onKeyEvent,
            child: MouseRegion(
              onHover: (_) => _showControls(),
              child: Stack(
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
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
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
                    onDoubleTap: () {
                      c.togglePlay();
                      _showControls();
                    },
                    onLongPressStart: _onLongPressStart,
                    onLongPressEnd: _onLongPressEnd,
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
                      if (snapshot.data != true) return const SizedBox.shrink();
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
                                    color: palette.accent.withValues(alpha: 0.4),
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

                  // 6. 控制层
                  IgnorePointer(
                    ignoring: !_controlsVisible,
                    child: AnimatedOpacity(
                      opacity: _controlsVisible ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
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
                ],
              ),
            ),
          ),
        );
      },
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
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      err,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 18),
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
    final title = c.hasMedia ? displayNameOf(c.currentPath) : '未在播放';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          _OverlayIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回（Esc）',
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
                StreamBuilder<Tracks>(
                  stream: player.stream.tracks,
                  initialData: player.state.tracks,
                  builder: (context, snapshot) {
                    final track = player.state.track.subtitle;
                    if (track.id == 'auto' || track.id == 'no') {
                      return const SizedBox.shrink();
                    }
                    final label = [track.title, track.language]
                        .whereType<String>()
                        .where((e) => e.trim().isNotEmpty)
                        .join(' · ');
                    return Text(
                      '字幕：${label.isEmpty ? track.codec ?? track.id : label}',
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
              tooltip: '画面与字幕',
              onTap: () => _showDisplaySettings(),
            ),
            _OverlayIconButton(
              icon: Icons.photo_camera_outlined,
              tooltip: '截图（S）',
              onTap: _takeScreenshot,
            ),
            ValueListenableBuilder<bool>(
              valueListenable: WindowService.pinned,
              builder: (context, pinned, _) => _OverlayIconButton(
                icon: pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                tooltip: pinned ? '取消置顶' : '窗口置顶',
                active: pinned,
                onTap: WindowService.toggleAlwaysOnTop,
              ),
            ),
            _OverlayIconButton(
              icon: Icons.picture_in_picture_alt_rounded,
              tooltip: '迷你模式',
              onTap: _enterMini,
            ),
          ] else ...[
            _OverlayIconButton(
              icon: Icons.tune_rounded,
              tooltip: '画面与字幕',
              onTap: () => _showDisplaySettings(),
            ),
            if (PipService.isSupported)
              _OverlayIconButton(
                icon: Icons.picture_in_picture_alt_rounded,
                tooltip: '画中画',
                onTap: _enterPip,
              ),
            _OverlayIconButton(
              icon: c.isFavorite(c.currentPath)
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              tooltip: c.isFavorite(c.currentPath) ? '取消收藏' : '收藏',
              onTap: () => c.toggleFavorite(c.currentPath),
            ),
          ],
          _OverlayIconButton(
            icon: Icons.subtitles_outlined,
            tooltip: '字幕',
            onTap: () => _showTracks(subtitle: true),
          ),
          _OverlayIconButton(
            icon: Icons.audiotrack_rounded,
            tooltip: '音轨',
            onTap: () => _showTracks(subtitle: false),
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
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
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
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 13,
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
    return Row(
      children: [
        _OverlayIconButton(
          icon: Icons.skip_previous_rounded,
          tooltip: '上一个',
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
          tooltip: '下一个',
          iconSize: 26,
          onTap: () {
            player.next();
            _showControls();
          },
        ),
        const SizedBox(width: 4),
        // 循环模式
        StreamBuilder<PlaylistMode>(
          stream: player.stream.playlistMode,
          initialData: player.state.playlistMode,
          builder: (context, snapshot) {
            final mode = snapshot.data ?? PlaylistMode.none;
            final (icon, tip) = switch (mode) {
              PlaylistMode.none => (
                  Icons.format_list_bulleted_rounded,
                  '顺序播放（点击切换）',
                ),
              PlaylistMode.loop => (Icons.repeat_rounded, '列表循环'),
              PlaylistMode.single => (Icons.repeat_one_rounded, '单曲循环'),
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
              message: '倍速播放（点击切换）',
              child: TextButton(
                onPressed: () {
                  c.cycleRate();
                  _showControls();
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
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
        const Spacer(),
        if (isDesktopPlatform) _buildVolumeControl(),
        _OverlayIconButton(
          icon: Icons.playlist_play_rounded,
          tooltip: '播放列表',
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
              tooltip: active ? '退出全屏（F）' : '全屏（F）',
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
              tooltip: '静音（M）',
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
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(
            icon,
            size: iconSize,
            color: active ? palette.accent : Colors.white,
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
    return Tooltip(
      message: playing ? '暂停（空格）' : '播放（空格）',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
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