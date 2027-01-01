// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/drop_resolver.dart';
import '../core/legal.dart';
import '../core/media_formats.dart';
import '../core/player_controller.dart';
import '../core/theme.dart';
import '../core/window_service.dart';
import 'player_page.dart';
import 'tabs/library_tab.dart';
import 'tabs/player_home_tab.dart';
import 'tabs/settings_tab.dart';
import 'widgets/lstorm_logo.dart';
import '../core/l10n/l10n.dart';

/// 应用外壳：自定义标题栏（桌面）+ 侧边导航（桌面）/ 底部导航（移动端）+ 拖拽打开（桌面）。
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller});

  final PlayerController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tabIndex = 0;
  bool _dragging = false;
  bool _playerOnTop = false;
  StreamSubscription<String>? _noticeSub;

  PlayerController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    // 播放页未在栈顶时，由外壳负责展示控制器提示（如启动恢复提示、排序/去重结果）。
    _noticeSub = c.notices.listen((message) {
      if (!_playerOnTop && mounted) _toast(message);
    });
  }

  @override
  void dispose() {
    unawaited(_noticeSub?.cancel());
    super.dispose();
  }

  Future<void> _openPlayer() async {
    if (_playerOnTop || !mounted) return;
    setState(() => _playerOnTop = true);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PlayerPage(controller: c)),
    );
    if (mounted) setState(() => _playerOnTop = false);
  }

  Future<void> _exitMiniAndOpenPlayer() async {
    await WindowService.setMiniMode(false);
    if (!mounted) return;
    _openPlayer();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _onDrop(DropDoneDetails detail) async {
    final paths = detail.files.map((f) => f.path).toList();
    await _openDroppedPaths(paths);
  }

  /// 桌面拖拽：文件夹递归扫描，媒体文件直接入列；不支持的文件类型给出提示。
  Future<void> _openDroppedPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    final dropped = await resolveDroppedPaths(paths);
    if (!mounted) return;
    final media = dropped.media;
    final subtitlePath =
        dropped.subtitles.isEmpty ? null : dropped.subtitles.first;
    final wasEmpty = !c.hasMedia;
    var openedPlayer = false;
    if (media.isNotEmpty) {
      if (wasEmpty) {
        await c.openPaths(media);
        if (!mounted) return;
        _openPlayer();
        openedPlayer = true;
      } else {
        await c.addPaths(media);
        if (!mounted) return;
        _toast(trArgs('已添加 {0} 个文件到播放列表', [media.length]));
      }
    }
    for (final playlist in dropped.playlists) {
      final wasEmptyBefore = !c.hasMedia;
      final count = await c.importM3uSource(playlist);
      if (!mounted) return;
      if (count == 0) continue;
      if (wasEmptyBefore) {
        if (!openedPlayer) {
          _openPlayer();
          openedPlayer = true;
        }
      } else {
        _toast(trArgs('已添加 {0} 个文件到播放列表', [count]));
      }
    }
    if (subtitlePath != null) {
      // 字幕只应挂到当前播放的媒体或刚从空列表打开的新媒体上；
      // 若媒体只是追加到已有列表，当前播放的仍是另一部片，不能错挂字幕。
      final subtitleTargetsDroppedMedia = media.isNotEmpty && wasEmpty;
      final subtitleOnlyForCurrent = media.isEmpty && c.hasMedia;
      if (c.hasMedia &&
          (subtitleTargetsDroppedMedia || subtitleOnlyForCurrent)) {
        final loaded =
            await c.loadExternalSubtitle(subtitlePath, secondary: false);
        if (loaded && mounted) {
          _toast(trArgs('已加载字幕：{0}', [displayNameOf(subtitlePath)]));
        }
      } else if (media.isEmpty && !c.hasMedia && mounted) {
        // 没有媒体可挂载字幕时给出明确反馈，而不是静默忽略。
        _toast(tr('没有找到可播放的媒体文件'));
      }
    }
    if (dropped.isEmpty && dropped.ignored > 0 && mounted) {
      _toast(tr('不支持的文件类型'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = StormPalette.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: WindowService.mini,
      builder: (context, mini, _) {
        if (mini && isDesktopPlatform) {
          return _MiniModeView(
            controller: c,
            onExit: () => WindowService.setMiniMode(false),
            onOpenPlayer: _exitMiniAndOpenPlayer,
          );
        }
        return Scaffold(
          backgroundColor: palette.background,
          body: _withDropTarget(
            Stack(
              children: [
                Column(
                  children: [
                    if (isDesktopPlatform) _DesktopTitleBar(controller: c),
                    Expanded(
                      // Android 15+ 强制 edge-to-edge：内容区需避让状态栏/刘海。
                      child: SafeArea(
                        top: !isDesktopPlatform,
                        bottom: false,
                        left: !isDesktopPlatform,
                        right: !isDesktopPlatform,
                        child: Row(
                          children: [
                            if (isDesktopPlatform)
                              _SideNav(
                                index: _tabIndex,
                                onChanged: (i) => setState(() => _tabIndex = i),
                              ),
                            Expanded(
                              child: IndexedStack(
                                index: _tabIndex,
                                children: [
                                  PlayerHomeTab(
                                    controller: c,
                                    onOpenPlayer: _openPlayer,
                                    active: _tabIndex == 0 && !_playerOnTop,
                                  ),
                                  LibraryTab(
                                    controller: c,
                                    onOpenPlayer: _openPlayer,
                                    active: _tabIndex == 1 && !_playerOnTop,
                                  ),
                                  SettingsTab(
                                    controller: c,
                                    active: _tabIndex == 2 && !_playerOnTop,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!isDesktopPlatform)
                      SafeArea(
                        top: false,
                        // 只避让底部手势条/Home 指示条；左右由 NavigationBar
                        // 自身按屏幕宽度均分，避免横屏左侧出现整块留白。
                        left: false,
                        right: false,
                        child: NavigationBar(
                          selectedIndex: _tabIndex,
                          onDestinationSelected: (i) =>
                              setState(() => _tabIndex = i),
                          height: 64,
                          labelBehavior:
                              NavigationDestinationLabelBehavior.alwaysShow,
                          destinations: [
                            NavigationDestination(
                              icon:
                                  const Icon(Icons.play_circle_outline_rounded),
                              selectedIcon:
                                  const Icon(Icons.play_circle_rounded),
                              label: tr('播放'),
                            ),
                            NavigationDestination(
                              icon: const Icon(Icons.video_library_outlined),
                              selectedIcon:
                                  const Icon(Icons.video_library_rounded),
                              label: tr('媒体库'),
                            ),
                            NavigationDestination(
                              icon: const Icon(Icons.settings_outlined),
                              selectedIcon: const Icon(Icons.settings_rounded),
                              label: tr('设置'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (_dragging)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Container(
                        color: palette.background.withValues(alpha: 0.78),
                        alignment: Alignment.center,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 36,
                            vertical: 28,
                          ),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: palette.accent,
                              width: 2,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.file_download_outlined,
                                size: 56,
                                color: palette.accent,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                tr('松开鼠标，立即播放'),
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tr('支持视频、音频、字幕与文件夹'),
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _withDropTarget(Widget child) {
    // 播放页在栈顶时禁用拖拽，避免不可见的 DropTarget 继续接收文件。
    if (!isDesktopPlatform || _playerOnTop) return child;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (detail) {
        setState(() => _dragging = false);
        _onDrop(detail);
      },
      child: child,
    );
  }
}

// -----------------------------------------------------------------------------
// 桌面标题栏
// -----------------------------------------------------------------------------

class _DesktopTitleBar extends StatelessWidget {
  const _DesktopTitleBar({required this.controller});

  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: p.titleBar,
        border: Border(bottom: BorderSide(color: p.divider)),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => WindowService.startDragging(),
              onDoubleTap: () => WindowService.toggleMaximize(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const LstormLogo(size: 22, iconOnly: true),
                    const SizedBox(width: 8),
                    Text(
                      'LstormPlayer',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tr('纯本地播放器'),
                        style: TextStyle(color: p.accent, fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: WindowService.pinned,
            builder: (context, pinned, _) => _WinButton(
              icon: pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              tooltip: pinned ? tr('取消置顶') : tr('窗口置顶'),
              active: pinned,
              onTap: WindowService.toggleAlwaysOnTop,
            ),
          ),
          _WinButton(
            icon: Icons.picture_in_picture_alt_rounded,
            tooltip: tr('迷你模式'),
            onTap: () => WindowService.setMiniMode(true),
          ),
          _WinButton(
            icon: Icons.remove_rounded,
            tooltip: tr('最小化'),
            onTap: WindowService.minimize,
          ),
          ValueListenableBuilder<bool>(
            valueListenable: WindowService.maximized,
            builder: (context, maximized, _) => _WinButton(
              icon: maximized
                  ? Icons.filter_none_rounded
                  : Icons.crop_square_rounded,
              tooltip: tr('最大化 / 还原'),
              onTap: WindowService.toggleMaximize,
            ),
          ),
          _WinButton(
            icon: Icons.close_rounded,
            tooltip: tr('关闭'),
            danger: true,
            onTap: () async {
              await controller.flush();
              await WindowService.close();
            },
          ),
        ],
      ),
    );
  }
}

class _WinButton extends StatefulWidget {
  const _WinButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final bool danger;

  @override
  State<_WinButton> createState() => _WinButtonState();
}

class _WinButtonState extends State<_WinButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final Color bg;
    if (_hover) {
      bg = widget.danger ? p.danger : p.surfaceAlt;
    } else {
      bg = Colors.transparent;
    }
    final Color fg = _hover && widget.danger
        ? Colors.white
        : (widget.active ? p.accent : p.textSecondary);
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: InkWell(
          onTap: widget.onTap,
          child: Container(
            width: 44,
            height: 40,
            color: bg,
            alignment: Alignment.center,
            child: Icon(widget.icon, size: 17, color: fg),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 桌面侧边导航
// -----------------------------------------------------------------------------

class _SideNav extends StatelessWidget {
  const _SideNav({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Container(
      width: 86,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(right: BorderSide(color: p.divider)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 18),
          _NavItem(
            icon: Icons.play_circle_outline_rounded,
            activeIcon: Icons.play_circle_rounded,
            label: tr('播放'),
            selected: index == 0,
            onTap: () => onChanged(0),
          ),
          _NavItem(
            icon: Icons.video_library_outlined,
            activeIcon: Icons.video_library_rounded,
            label: tr('媒体库'),
            selected: index == 1,
            onTap: () => onChanged(1),
          ),
          _NavItem(
            icon: Icons.settings_outlined,
            activeIcon: Icons.settings_rounded,
            label: tr('设置'),
            selected: index == 2,
            onTap: () => onChanged(2),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              'v$kAppVersion',
              style: TextStyle(color: p.textSecondary, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      p.accent.withValues(alpha: 0.26),
                      p.accentAlt.withValues(alpha: 0.10),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(14),
            border: selected
                ? Border.all(color: p.accent.withValues(alpha: 0.45))
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 24,
                color: selected ? p.accent : p.textSecondary,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? p.accent : p.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 迷你模式
// -----------------------------------------------------------------------------

class _MiniModeView extends StatelessWidget {
  const _MiniModeView({
    required this.controller,
    required this.onExit,
    required this.onOpenPlayer,
  });

  final PlayerController controller;
  final VoidCallback onExit;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final player = controller.player;
    return Material(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Video(
            controller: controller.videoController,
            controls: NoVideoControls,
            fit: BoxFit.contain,
          ),
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            // 迷你模式窗口无系统标题栏：顶栏整条区域可拖动窗口，双击返回主界面。
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => WindowService.startDragging(),
              onDoubleTap: onOpenPlayer,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xAA000000), Color(0x00000000)],
                  ),
                ),
                child: Row(
                  children: [
                    const LstormLogo(size: 16, iconOnly: true),
                    const SizedBox(width: 6),
                    Expanded(
                      child: StreamBuilder<Playlist>(
                        stream: player.stream.playlist,
                        initialData: player.state.playlist,
                        builder: (context, snap) {
                          final list = snap.data?.medias ?? const <Media>[];
                          final idx = snap.data?.index ?? -1;
                          final title = idx >= 0 && idx < list.length
                              ? controller
                                  .displayNameFor(controller.uriOf(list[idx]))
                              : 'LstormPlayer';
                          return Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        },
                      ),
                    ),
                    _MiniIcon(
                      icon: Icons.open_in_full_rounded,
                      tooltip: tr('返回主界面'),
                      onTap: onOpenPlayer,
                    ),
                    _MiniIcon(
                      icon: Icons.close_fullscreen_rounded,
                      tooltip: tr('退出迷你模式'),
                      onTap: onExit,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: StreamBuilder<bool>(
              stream: player.stream.playing,
              initialData: player.state.playing,
              builder: (context, snap) {
                final playing = snap.data ?? false;
                return GestureDetector(
                  onTap: playing ? null : controller.togglePlay,
                  child: AnimatedOpacity(
                    opacity: playing ? 0.0 : 0.9,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: p.accent.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniIcon extends StatelessWidget {
  const _MiniIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 16, color: Colors.white),
        ),
      ),
    );
  }
}
