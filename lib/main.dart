// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'core/device_picker.dart';
import 'core/intent_service.dart';
import 'core/l10n/l10n.dart';
import 'core/media_formats.dart';
import 'core/playback_service.dart';
import 'core/models.dart';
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
  setL10nLang(controller.settings.language);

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

  // 注意：必须先 runApp 让首帧渲染，再恢复会话。
  // media_kit 的 VideoController 要等首帧回调后才完成初始化，而
  // setProperty / open 会等待 VideoController；若在 runApp 之前 await
  // restoreSession，会形成「main 等 VideoController → VideoController 等首帧
  // → 首帧等 runApp → runApp 等 main」的死锁（Android 上表现为启动白屏）。
  runApp(LstormPlayerApp(controller: controller));
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_bootstrapPlayback(controller, args));
  });
}

Future<void> _bootstrapPlayback(
  PlayerController controller,
  List<String> args,
) async {
  // Android：恢复播放列表 / 从系统「打开方式」重开 MediaStore URI 需要媒体读取权限。
  if (DevicePicker.isSupported) {
    try {
      await DevicePicker.ensureMediaPermissions();
    } catch (_) {}
  }
  try {
    await controller.restoreSession();
  } catch (_) {
    // 会话恢复失败不影响应用启动。
  }
  // 系统「打开方式 / 文件关联」与命令行参数。
  await _bindExternalOpen(controller, args);
}

Future<void> _bindExternalOpen(
    PlayerController controller, List<String> args) async {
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

class LstormPlayerApp extends StatefulWidget {
  const LstormPlayerApp({super.key, required this.controller});

  final PlayerController controller;

  @override
  State<LstormPlayerApp> createState() => _LstormPlayerAppState();
}

class _LstormPlayerAppState extends State<LstormPlayerApp> {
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
        final settings = widget.controller.settings;
        setL10nLang(settings.language);
        final palette = StormPalette.fromSettings(settings);
        final locale = Locale(settings.language);
        // 状态栏图标明暗跟随主题（Android 15+ edge-to-edge 下尤其重要）。
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: palette.isDark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: MaterialApp(
            title: 'LstormPlayer',
            debugShowCheckedModeBanner: false,
            locale: locale,
            supportedLocales: [
              for (final code in kLanguageList) Locale(code),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: buildStormTheme(palette),
            home: AppShell(controller: widget.controller),
          ),
        );
      },
    );
  }
}
