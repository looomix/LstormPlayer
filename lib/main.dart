// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'core/intent_service.dart';
import 'core/media_formats.dart';
import 'core/playback_service.dart';
import 'core/player_controller.dart';
import 'core/storage.dart';
import 'core/theme.dart';
import 'core/window_service.dart';
import 'ui/app_shell.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // media_kit（libmpv）全局初始化，必须在创建 Player 之前调用。
  MediaKit.ensureInitialized();
  final storage = await AppStorage.load();
  final controller = PlayerController(storage: storage);

  // 音频焦点：来电 / 其他 App 播放时自动暂停并恢复。
  unawaited(
    PlaybackService.init(
      onInterruption: controller.handleAudioInterruption,
    ),
  );

  // 桌面窗口：恢复上次的位置/尺寸，并在移动/缩放后防抖保存。
  await WindowService.init(
    saved: storage.readWindowBounds(),
    onSave: storage.writeWindowBounds,
  );

  await controller.restoreSession();

  // 系统「打开方式 / 文件关联」与命令行参数。
  unawaited(_bindExternalOpen(controller, args));

  runApp(StormPlayerApp(controller: controller));
}

Future<void> _bindExternalOpen(PlayerController controller, List<String> args) async {
  try {
    final initialUri = await IntentService.takeInitialUri();
    if (initialUri != null && initialUri.isNotEmpty) {
      await controller.openPaths([initialUri]);
    }
    IntentService.opened.listen((uri) {
      if (uri.isEmpty) return;
      if (isMediaFile(uri) || uri.contains('://')) {
        controller.openPaths([uri]);
      }
    });
    if (isDesktopPlatform) {
      final media = IntentService.mediaArgs(args).where(isMediaFile).toList();
      if (media.isNotEmpty) {
        await controller.openPaths(media);
      }
    }
  } catch (_) {
    // 外部打开失败不影响应用启动。
  }
}

class StormPlayerApp extends StatefulWidget {
  const StormPlayerApp({super.key, required this.controller});

  final PlayerController controller;

  @override
  State<StormPlayerApp> createState() => _StormPlayerAppState();
}

class _StormPlayerAppState extends State<StormPlayerApp> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: _flush,
      onDetach: _flush,
      onExitRequested: () async {
        await widget.controller.flush();
        if (isDesktopPlatform) await WindowService.saveBounds();
        return AppExitResponse.exit;
      },
    );
  }

  Future<void> _flush() => widget.controller.flush();

  @override
  void dispose() {
    _lifecycle?.dispose();
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final palette = StormPalette.fromSettings(widget.controller.settings);
        return MaterialApp(
          title: 'StormPlayer',
          debugShowCheckedModeBanner: false,
          theme: buildStormTheme(palette),
          home: AppShell(controller: widget.controller),
        );
      },
    );
  }
}