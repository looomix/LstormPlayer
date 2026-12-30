// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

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
                  _bootFailedLabel(),
                  textAlign: TextAlign.center,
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

/// 启动失败兜底文案：此时 l10n 尚未初始化，按系统语言给出中文或英文提示。
String _bootFailedLabel() {
  final lang = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  if (lang.toLowerCase().startsWith('zh')) return '启动失败，请重新打开应用';
  return 'Failed to start. Please reopen the app.';
}

/// 引导阶段是否仍在恢复会话/处理初始外部打开；期间收到的 opened 事件先排队，
/// 避免与 restoreSession 并发互抢，同时防止事件在无监听者时被丢弃。
bool _externalBootstrapping = true;
final List<String> _pendingExternalOpens = <String>[];
StreamSubscription<String>? _intentOpenSub;

Future<void> _openExternalTargets(
  PlayerController controller,
  List<String> targets,
) async {
  if (controller.isDisposed || targets.isEmpty) return;
  final media = <String>[];
  final playlists = <String>[];
  for (final target in targets) {
    if (target.isEmpty) continue;
    if (isPlaylistFile(target)) {
      playlists.add(target);
    } else if (isMediaFile(target) ||
        target.startsWith('content://') ||
        target.startsWith('file://')) {
      media.add(target);
    }
  }
  try {
    if (media.isNotEmpty) await controller.openPaths(media);
    for (final playlist in playlists) {
      if (controller.isDisposed) return;
      await controller.importM3uSource(playlist);
    }
  } catch (_) {
    // 外部打开失败不影响应用继续运行。
  }
}

Future<void> _bootstrapPlayback(
  PlayerController controller,
  List<String> args,
) async {
  _externalBootstrapping = true;
  _pendingExternalOpens.clear();
  // 先绑定监听再取初始 URI：原生侧在 getInitialUri 后即认为 Dart 已就绪，
  // 恢复会话期间若有新意图到达，会先进入队列而不是被丢弃。
  _bindExternalOpen(controller);
  // 先检查是否有「打开方式 / 命令行」传入的外部文件：有则直接打开新文件，
  // 跳过旧会话恢复，避免冷启动时先加载一次旧列表再被替换（出现双次加载闪烁）。
  var external = const <String>[];
  try {
    final initialUri = await IntentService.takeInitialUri();
    if (initialUri != null && initialUri.isNotEmpty) {
      external = <String>[initialUri];
    } else if (isDesktopPlatform) {
      external = IntentService.mediaArgs(args)
          .where((a) => isMediaFile(a) || isPlaylistFile(a))
          .toList();
    }
  } catch (_) {
    // 读取外部打开参数失败时按普通启动处理。
  }
  try {
    if (controller.isDisposed) return;
    if (external.isNotEmpty) {
      await _openExternalTargets(controller, external);
    } else {
      await controller.restoreSession();
    }
  } catch (_) {
    // 会话恢复 / 外部打开失败不影响应用启动。
  }
  _externalBootstrapping = false;
  if (controller.isDisposed || _pendingExternalOpens.isEmpty) return;
  final latest = _pendingExternalOpens.last;
  _pendingExternalOpens.clear();
  await _openExternalTargets(controller, <String>[latest]);
}

void _bindExternalOpen(PlayerController controller) {
  try {
    unawaited(_intentOpenSub?.cancel());
    _intentOpenSub = IntentService.opened.listen((uri) {
      if (controller.isDisposed || uri.isEmpty) return;
      if (_externalBootstrapping) {
        _pendingExternalOpens.add(uri);
        return;
      }
      unawaited(_openExternalTargets(controller, <String>[uri]));
    });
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
