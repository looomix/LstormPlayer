// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'models.dart';

/// 当前平台是否为桌面端（Windows / macOS / Linux）。
bool get isDesktopPlatform =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

/// 当前平台是否为移动端（Android / iOS）。
bool get isMobilePlatform => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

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
  static WindowBounds? _lastNormalBounds;
  static bool _wasMaximizedBeforeMini = false;
  static bool _pinnedBeforeMini = false;

  /// 迷你模式 / 置顶 / 全屏状态，供界面响应式刷新。
  static final ValueNotifier<bool> mini = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> pinned = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> fullScreen = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> maximized = ValueNotifier<bool>(false);

  static Size? _savedSize;
  static Offset? _savedPos;
  static const Size _normalMin = Size(960, 620);

  static Future<void> init({
    WindowBounds? saved,
    Future<void> Function(WindowBounds bounds)? onSave,
  }) async {
    if (!isDesktopPlatform || _initialized) return;
    _onSave = onSave;
    await windowManager.ensureInitialized();
    final restored = saved == null ? null : await clampToVisible(saved);
    final options = WindowOptions(
      size: restored == null
          ? defaultSize
          : Size(restored.width, restored.height),
      minimumSize: const Size(960, 620),
      center: saved == null,
      title: 'LstormPlayer',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      backgroundColor: Colors.transparent,
    );
    _lastNormalBounds = restored;
    await windowManager.waitUntilReadyToShow(options, () async {
      if (restored != null && !restored.maximized) {
        await windowManager.setPosition(Offset(restored.x, restored.y));
      }
      if (restored != null && restored.maximized) {
        await windowManager.maximize();
      }
      await windowManager.show();
      await windowManager.focus();
      maximized.value = restored?.maximized ?? false;
    });
    _bridge = _WindowBridge();
    windowManager.addListener(_bridge!);
    _initialized = true;
    if (_lastNormalBounds == null) {
      // 首次启动记录默认窗口尺寸，避免用户直接最大化时把全屏尺寸当成普通尺寸保存。
      await saveBounds();
    }
  }

  /// 把保存的窗口边框夹紧到当前仍存在的显示器可用区域。
  ///
  /// 多显示器被拔掉 / 分辨率变化后，旧坐标可能落在不存在的区域；此时把窗口
  /// 移回主显示器内，并保证标题栏（至少 48px）始终可见、可拖动。
  static Future<WindowBounds> clampToVisible(WindowBounds saved) async {
    try {
      final displays = await screenRetriever.getAllDisplays();
      final primary = await screenRetriever.getPrimaryDisplay();
      final pool = displays.isEmpty ? <Display>[primary] : displays;
      Display? target;
      var bestArea = 0.0;
      final left = saved.x;
      final top = saved.y;
      final right = saved.x + saved.width;
      final bottom = saved.y + saved.height;
      for (final d in pool) {
        final pos = d.visiblePosition ?? Offset.zero;
        final size = d.visibleSize ?? d.size;
        final ix = (right < pos.dx + size.width ? right : pos.dx + size.width) -
            (left > pos.dx ? left : pos.dx);
        final iy =
            (bottom < pos.dy + size.height ? bottom : pos.dy + size.height) -
                (top > pos.dy ? top : pos.dy);
        final area = ix > 0 && iy > 0 ? ix * iy : 0.0;
        if (area > bestArea) {
          bestArea = area;
          target = d;
        }
      }
      target ??= primary;
      final pos = target.visiblePosition ?? Offset.zero;
      final avail = target.visibleSize ?? target.size;
      return clampBoundsToRect(saved, pos & avail);
    } catch (_) {
      return saved;
    }
  }

  /// 纯函数：把窗口边框夹紧到显示器可用区域 [visible]（便于单元测试）。
  static WindowBounds clampBoundsToRect(WindowBounds saved, Rect visible) {
    if (visible.width <= 0 || visible.height <= 0) return saved;
    final minW = math.min(320.0, visible.width);
    final minH = math.min(96.0, visible.height);
    final w = saved.width.clamp(minW, visible.width).toDouble();
    final h = saved.height.clamp(minH, visible.height).toDouble();
    final minX = visible.left;
    final maxX = visible.right - w;
    final minY = visible.top;
    final maxY = visible.bottom - 48.0;
    final x = saved.x.clamp(minX, maxX < minX ? minX : maxX).toDouble();
    final y = saved.y.clamp(minY, maxY < minY ? minY : maxY).toDouble();
    return WindowBounds(
      x: x,
      y: y,
      width: w,
      height: h,
      maximized: saved.maximized,
    );
  }

  static Future<WindowBounds?> _captureBounds() async {
    final maximized = await windowManager.isMaximized();
    if (maximized) {
      // 最大化时仍保留进入最大化之前的普通窗口尺寸，取消最大化/下次启动才能恢复。
      final normal = _lastNormalBounds;
      if (normal == null) return null;
      return WindowBounds(
        x: normal.x,
        y: normal.y,
        width: normal.width,
        height: normal.height,
        maximized: true,
      );
    }
    final size = await windowManager.getSize();
    final pos = await windowManager.getPosition();
    if (size.width < 320 || size.height < 96) return null;
    final bounds = WindowBounds(
      x: pos.dx,
      y: pos.dy,
      width: size.width,
      height: size.height,
      maximized: false,
    );
    _lastNormalBounds = bounds;
    return bounds;
  }

  static void _scheduleSave() {
    if (!isDesktopPlatform || _onSave == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(saveBounds());
    });
  }

  /// 立即保存当前窗口位置/尺寸（退出前调用）。
  static Future<void> saveBounds() async {
    if (!isDesktopPlatform || _onSave == null || mini.value) return;
    try {
      final bounds = await _captureBounds();
      if (bounds == null) return;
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
    maximized.value = await windowManager.isMaximized();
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
      _pinnedBeforeMini = pinned.value;
      if (fullScreen.value) {
        await setFullScreen(false);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      _wasMaximizedBeforeMini = await windowManager.isMaximized();
      if (_wasMaximizedBeforeMini) {
        await windowManager.unmaximize();
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
      final size = await windowManager.getSize();
      final pos = await windowManager.getPosition();
      if (size.width >= 320 && size.height >= 96) {
        _savedSize = size;
        _savedPos = pos;
        _lastNormalBounds = WindowBounds(
          x: pos.dx,
          y: pos.dy,
          width: size.width,
          height: size.height,
          maximized: false,
        );
      }
      await windowManager.setMinimumSize(const Size(320, 96));
      await windowManager.setSize(const Size(420, 140));
      await windowManager.setAlwaysOnTop(true);
      pinned.value = true;
      mini.value = true;
    } else {
      await windowManager.setMinimumSize(_normalMin);
      await windowManager.setSize(_savedSize ?? defaultSize);
      if (_savedPos != null) {
        await windowManager.setPosition(_savedPos!);
      }
      // 恢复进入迷你模式前的置顶与最大化状态。
      await setAlwaysOnTop(_pinnedBeforeMini);
      pinned.value = _pinnedBeforeMini;
      mini.value = false;
      if (_wasMaximizedBeforeMini) {
        _wasMaximizedBeforeMini = false;
        await windowManager.maximize();
      }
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
  void onWindowMaximize() {
    WindowService.maximized.value = true;
    WindowService._scheduleSave();
  }

  @override
  void onWindowUnmaximize() {
    WindowService.maximized.value = false;
    WindowService._scheduleSave();
  }

  @override
  void onWindowClose() {
    unawaited(WindowService.saveBounds());
  }
}
