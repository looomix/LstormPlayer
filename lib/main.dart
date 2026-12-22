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

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  // media_kit（libmpv）全局初始化，必须在创建 Player 之前调用。
  MediaKit.ensureInitialized();
  runApp(_LstormBootstrap(args: args));
}

/// 启动引导：先渲染首帧与轻量占位，再异步加载本地存储与窗口，缩短冷启动白屏。
class _LstormBootstrap extends StatefulWidget {
  const _LstormBootstrap({required this.args});

  final List<String> args;

  @override
  State<_LstormBootstrap> createState() => _LstormBootstrapState();
}

class _LstormBootstrapState extends State<_LstormBootstrap> {
  PlayerController? _controller;
  AppStorage? _storage;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final storage = await AppStorage.load();
      final controller = PlayerController(storage: storage);
      setL10nLang(controller.settings.language);
      if (!mounted) {
        controller.dispose();
        storage.dispose();
        return;
      }
      _storage = storage;
      setState(() => _controller = controller);

      // 音频焦点：来电 / 其他 App 播放时自动暂停并恢复。
      unawaited(
        PlaybackService.init(
          onInterruption: controller.handleAudioInterruption,
          onBecomingNoisy: controller.handleBecomingNoisy,
        ),
      );
      // 注意：必须先让首帧渲染，再恢复会话与桌面窗口。
      // media_kit 的 VideoController 要等首帧回调后才完成初始化，而
      // setProperty / open 会等待 VideoController；若在 runApp 之前 await
      // restoreSession，会形成「main 等 VideoController → VideoController 等首帧
      // → 首帧等 runApp → runApp 等 main」的死锁（Android 上表现为启动白屏）。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isDesktopPlatform) {
          unawaited(
            WindowService.init(
              saved: storage.readWindowBounds(),
              onSave: (bounds) async {
                // 保存后立即落盘，避免关闭窗口时 350ms 去抖队列来不及写出。
                await storage.writeWindowBounds(bounds);
                await storage.flush();
              },
            ),
          );
        }
        unawaited(_bootstrapPlayback(controller, widget.args));
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _storage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller != null) {
      return LstormPlayerApp(controller: controller);
    }
    const palette = StormPalette.classicBlue;
    return MaterialApp(
      title: 'LstormPlayer',
      debugShowCheckedModeBanner: false,
      theme: buildStormTheme(palette),
      home: Scaffold(
        backgroundColor: palette.background,
        body: Center(
          child: _failed
              ? Text(
                  '启动失败，请重新打开应用',
                  style: TextStyle(color: palette.textPrimary, fontSize: 15),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_circle_fill_rounded,
                      size: 56,
                      color: palette.accent,
                    ),
                    const SizedBox(height: 12),
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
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

StreamSubscription<String>? _intentOpenSub;

Future<void> _bindExternalOpen(
    PlayerController controller, List<String> args) async {
  try {
    final initialUri = await IntentService.takeInitialUri();
    if (controller.isDisposed) return;
    if (initialUri != null && initialUri.isNotEmpty) {
      await controller.openPaths([initialUri]);
    }
    await _intentOpenSub?.cancel();
    _intentOpenSub = IntentService.opened.listen((uri) {
      if (controller.isDisposed || uri.isEmpty) return;
      if (isMediaFile(uri) ||
          uri.startsWith('content://') ||
          uri.startsWith('file://')) {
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
      onPause: _onPause,
      onResume: _onResume,
      onHide: _flush,
      onDetach: _flush,
      onExitRequested: () async {
        if (isDesktopPlatform) await WindowService.saveBounds();
        await widget.controller.flush();
        return AppExitResponse.exit;
      },
    );
  }

  Future<void> _flush() => widget.controller.flush();

  Future<void> _onPause() async {
    await widget.controller.handleAppLifecycle(true);
    await widget.controller.flush();
  }

  Future<void> _onResume() => widget.controller.handleAppLifecycle(false);

  @override
  void dispose() {
    _lifecycle?.dispose();
    unawaited(_intentOpenSub?.cancel());
    _intentOpenSub = null;
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: widget.controller.appearanceRevision,
      builder: (context, _, __) {
        final settings = widget.controller.settings;
        setL10nLang(settings.language);
        final palette = StormPalette.fromSettings(settings);
        final locale = localeForLanguage(settings.language);
        // 状态栏图标明暗跟随主题（Android 15+ edge-to-edge 下尤其重要）。
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (palette.isDark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: palette.surface,
            systemNavigationBarIconBrightness:
                palette.isDark ? Brightness.light : Brightness.dark,
          ),
          child: MaterialApp(
            title: 'LstormPlayer',
            debugShowCheckedModeBanner: false,
            locale: locale,
            supportedLocales: [
              for (final code in kLanguageList) localeForLanguage(code),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: buildStormTheme(palette),
            builder: (context, child) => Directionality(
              textDirection:
                  isCurrentLtr ? TextDirection.ltr : TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
            home: AppShell(controller: widget.controller),
          ),
        );
      },
    );
  }
}
