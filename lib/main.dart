// ignore_for_file: deprecated_member_use
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'core/player_controller.dart';
import 'core/storage.dart';
import 'core/theme.dart';
import 'core/window_service.dart';
import 'ui/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // media_kit（libmpv）全局初始化，必须在创建 Player 之前调用。
  MediaKit.ensureInitialized();
  final storage = await AppStorage.load();
  final controller = PlayerController(storage: storage);
  await WindowService.init();
  await controller.restoreSession();
  runApp(StormPlayerApp(controller: controller));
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
        final palette = StormPalette.byId(widget.controller.settings.skinId);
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