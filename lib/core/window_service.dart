// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'models.dart';

/// 当前平台是否为桌面端（Windows / macOS / Linux）。
bool get isDesktopPlatform =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

/// 当前平台是否为移动端（Android / iOS）。
bool get isMobilePlatform =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// 桌面端窗口能力封装：无边框标题栏、置顶、迷你模式、全屏、窗口位置/尺寸持久化。
///
/// 所有方法在移动端调用都是无害的空操作。
class WindowService {
  const WindowService._();

  static const Size defaultSize = Size(1240, 780);

  static bool _initialized = false;
  static _WindowBridge? _bridge;
  static Future<void> Function(WindowBounds bounds)? _onSave;
  static Timer? _saveTimer;
  static WindowBounds? _lastBounds;

  /// 迷你模式 / 置顶 / 全屏状态，供界面响应式刷新。
  static final ValueNotifier<bool> mini = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> pinned = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> fullScreen = ValueNotifier<bool>(false);

  static Size? _savedSize;
  static Offset? _savedPos;
  static Size _normalMin = const Size(960, 620);

  static Future<void> init({
    WindowBounds? saved,
    Future<void> Function(WindowBounds bounds)? onSave,
  }) async {
    if (!isDesktopPlatform || _initialized) return;
    _onSave = onSave;
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      size: saved == null
          ? defaultSize
          : Size(saved.width.clamp(320, 10000).toDouble(),
              saved.height.clamp(96, 10000).toDouble()),
      minimumSize: const Size(960, 620),
      center: saved == null,
      title: 'LstormPlayer',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      backgroundColor: Colors.transparent,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      if (saved != null && !saved.maximized) {
        // 仅当保存的位置仍落在某个显示器可见范围内才恢复，避免窗口跑到屏幕外。
        if (_isOnScreen(saved.x, saved.y)) {
          await windowManager.setPosition(Offset(saved.x, saved.y));
        }
      }
      if (saved != null && saved.maximized) {
        await windowManager.maximize();
      }
      await windowManager.show();
      await windowManager.focus();
    });
    _bridge = _WindowBridge();
    windowManager.addListener(_bridge!);
    _initialized = true;
  }

  static bool _isOnScreen(double x, double y) {
    // 留 80px 容差，避免标题栏完全移出屏幕无法拖回。
    return x > -4000 && y > -4000 && x < 12000 && y < 12000;
  }

  static Future<WindowBounds> _captureBounds() async {
    final maximized = await windowManager.isMaximized();
    final Size size;
    final Offset pos;
    if (maximized && _lastBounds != null) {
      size = Size(_lastBounds!.width, _lastBounds!.height);
      pos = Offset(_lastBounds!.x, _lastBounds!.y);
    } else {
      size = await windowManager.getSize();
      pos = await windowManager.getPosition();
    }
    return WindowBounds(
      x: pos.dx,
      y: pos.dy,
      width: size.width,
      height: size.height,
      maximized: maximized,
    );
  }

  static void _scheduleSave() {
    if (!isDesktopPlatform || _onSave == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () => saveBounds());
  }

  /// 立即保存当前窗口位置/尺寸（退出前调用）。
  static Future<void> saveBounds() async {
    if (!isDesktopPlatform || _onSave == null || mini.value) return;
    try {
      final bounds = await _captureBounds();
      if (bounds.width < 320 || bounds.height < 96) return;
      _lastBounds = bounds;
      await _onSave?.call(bounds);
    } catch (_) {
      // 忽略窗口已销毁等异常。
    }
  }

  static Future<void> startDragging() async {
    if (!isDesktopPlatform) return;
    await windowManager.startDragging();
  }

  static Future<void> minimize() async {
    if (!isDesktopPlatform) return;
    await windowManager.minimize();
  }

  static Future<void> toggleMaximize() async {
    if (!isDesktopPlatform) return;
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  static Future<void> close() async {
    if (!isDesktopPlatform) return;
    await saveBounds();
    await windowManager.close();
  }

  static Future<void> setAlwaysOnTop(bool value) async {
    if (!isDesktopPlatform) return;
    try {
      await windowManager.setAlwaysOnTop(value);
    } catch (_) {}
    pinned.value = value;
  }

  static Future<void> toggleAlwaysOnTop() => setAlwaysOnTop(!pinned.value);

  static Future<void> setFullScreen(bool value) async {
    if (!isDesktopPlatform) return;
    final target = value && mini.value ? false : value;
    try {
      await windowManager.setFullScreen(target);
    } catch (_) {}
    fullScreen.value = target;
  }

  static Future<void> toggleFullScreen() => setFullScreen(!fullScreen.value);

  /// 进入 / 退出迷你模式：小窗置顶，仅保留画面与精简控制。
  static Future<void> setMiniMode(bool value) async {
    if (!isDesktopPlatform) return;
    if (value == mini.value) return;
    if (value) {
      _savedSize = await windowManager.getSize();
      _savedPos = await windowManager.getPosition();
      if (fullScreen.value) {
        await windowManager.setFullScreen(false);
        fullScreen.value = false;
      }
      _normalMin = const Size(960, 620);
      await windowManager.setMinimumSize(const Size(320, 96));
      await windowManager.setSize(const Size(420, 140));
      await windowManager.setAlwaysOnTop(true);
      pinned.value = true;
      mini.value = true;
    } else {
      await windowManager.setAlwaysOnTop(false);
      pinned.value = false;
      await windowManager.setMinimumSize(_normalMin);
      await windowManager.setSize(_savedSize ?? defaultSize);
      if (_savedPos != null) {
        await windowManager.setPosition(_savedPos!);
      }
      mini.value = false;
      _scheduleSave();
    }
  }

  static Future<void> toggleMiniMode() => setMiniMode(!mini.value);
}

class _WindowBridge with WindowListener {
  @override
  void onWindowMove() => WindowService._scheduleSave();

  @override
  void onWindowResize() => WindowService._scheduleSave();

  @override
  void onWindowMaximize() => WindowService._scheduleSave();

  @override
  void onWindowUnmaximize() => WindowService._scheduleSave();

  @override
  void onWindowClose() {
    WindowService.saveBounds();
  }
}