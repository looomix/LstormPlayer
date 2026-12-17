// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// 当前平台是否为桌面端（Windows / macOS / Linux）。
bool get isDesktopPlatform =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

/// 当前平台是否为移动端（Android / iOS）。
bool get isMobilePlatform =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// 桌面端窗口能力封装（P2）：无边框标题栏、置顶、迷你模式、全屏、最小化/最大化。
///
/// 所有方法在移动端调用都是无害的空操作。
class WindowService {
  const WindowService._();

  static bool _initialized = false;

  /// 迷你模式 / 置顶 / 全屏状态，供界面响应式刷新。
  static final ValueNotifier<bool> mini = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> pinned = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> fullScreen = ValueNotifier<bool>(false);

  static Size? _savedSize;
  static Offset? _savedPos;

  static Future<void> init() async {
    if (!isDesktopPlatform || _initialized) return;
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(1240, 780),
      minimumSize: Size(960, 620),
      center: true,
      title: 'StormPlayer',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      backgroundColor: Colors.transparent,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
    _initialized = true;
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
    await windowManager.close();
  }

  static Future<void> setAlwaysOnTop(bool value) async {
    if (!isDesktopPlatform) return;
    await windowManager.setAlwaysOnTop(value);
    pinned.value = value;
  }

  static Future<void> toggleAlwaysOnTop() => setAlwaysOnTop(!pinned.value);

  static Future<void> setFullScreen(bool value) async {
    if (!isDesktopPlatform) return;
    final target = value && mini.value ? false : value;
    await windowManager.setFullScreen(target);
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
      await windowManager.setMinimumSize(const Size(320, 96));
      await windowManager.setSize(const Size(420, 140));
      await windowManager.setAlwaysOnTop(true);
      pinned.value = true;
      mini.value = true;
    } else {
      await windowManager.setAlwaysOnTop(false);
      pinned.value = false;
      await windowManager.setMinimumSize(const Size(960, 620));
      await windowManager.setSize(_savedSize ?? const Size(1240, 780));
      if (_savedPos != null) {
        await windowManager.setPosition(_savedPos!);
      }
      mini.value = false;
    }
  }

  static Future<void> toggleMiniMode() => setMiniMode(!mini.value);
}