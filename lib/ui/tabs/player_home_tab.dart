// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/device_picker.dart';
import '../../core/format.dart';
import '../../core/m3u.dart';
import '../../core/media_scanner.dart';
import '../../core/player_controller.dart';
import '../../core/theme.dart';
import '../design.dart';
import '../widgets/active_listenable_builder.dart';
import '../widgets/busy_guard.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/lstorm_logo.dart';
import '../../core/l10n/l10n.dart';

/// 首页「播放」标签：欢迎引导 / 继续播放 / 当前播放列表。
class PlayerHomeTab extends StatefulWidget {
  const PlayerHomeTab({
    super.key,
    required this.controller,
    required this.onOpenPlayer,
    this.active = true,
  });

  final PlayerController controller;
  final VoidCallback onOpenPlayer;

  /// 当前是否为可见页签；隐藏时暂停响应控制器通知，避免无意义重建。
  final bool active;

  @override
  State<PlayerHomeTab> createState() => _PlayerHomeTabState();
}

class _PlayerHomeTabState extends State<PlayerHomeTab> with BusyGuard {
  PlayerController get controller => widget.controller;
  VoidCallback get onOpenPlayer => widget.onOpenPlayer;
  PlayerController get c => controller;

  static const List<String> _showcaseFormats = [
    'mp4',
    'mkv',
    'avi',
    'rmvb',
    'flv',
    'mov',
    'wmv',
    'ts',
    'm2ts',
    'webm',
    'mp3',
    'flac',
    'ape',
    'aac',
    'wav',
    'ogg',
    'dts',
    'ac3',
    'srt',
    'ass',
    'ssa',
    'sub',
    'smi',
    'vtt',
  ];

  Future<void> _pickFiles(BuildContext context) =>
      runGuarded('pickFiles', () async {
        final List<String> paths;
        if (DevicePicker.isSupported) {
          // Android 走 SAF：返回 content:// URI，避免 file_picker 把大视频复制到缓存目录。
          paths = await DevicePicker.pickFiles(multiple: true);
        } else {
          final result = await FilePicker.platform.pickFiles(
            allowMultiple: true,
            type: FileType.any,
          );
          paths =
              result?.files.map((f) => f.path).whereType<String>().toList() ??
                  const <String>[];
        }
        if (paths.isEmpty) return;
        if (!c.hasMedia) {
          await c.openPaths(paths);
          onOpenPlayer();
        } else {
          await c.addPaths(paths);
          if (!context.mounted) return;
          _toast(context, trArgs('已添加 {0} 个文件到播放列表', [paths.length]));
        }
      });

  Future<void> _pickFolder(BuildContext context) =>
      runGuarded('pickFolder', () async {
        final dirPath = await FilePicker.platform.getDirectoryPath();
        if (dirPath == null) return;
        final files = await scanMediaFolderInIsolate(dirPath);
        if (!context.mounted) return;
        if (files.isEmpty) {
          _toast(context, tr('该文件夹下没有找到可播放的媒体文件'));
          return;
        }
        if (!c.hasMedia) {
          await c.openPaths(files);
          onOpenPlayer();
        } else {
          await c.addPaths(files);
          if (!context.mounted) return;
          _toast(context, trArgs('已添加 {0} 个文件到播放列表', [files.length]));
        }
      });

  Future<void> _openSingle(BuildContext context, String path) =>
      runGuarded('openSingle', () async {
        await c.openPaths([path]);
        onOpenPlayer();
      });

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _importM3u(BuildContext context) =>
      runGuarded('importM3u', () async {
        try {
          final result = await FilePicker.platform.pickFiles(
            allowMultiple: false,
            type: FileType.custom,
            allowedExtensions: const ['m3u', 'm3u8'],
          );
          final path = result?.files.single.path;
          if (path == null) return;
          final bytes = await File(path).readAsBytes();
          final content = decodeM3uBytes(bytes);
          final baseDir = File(path).parent.path;
          final count = await c.importM3u(content, baseDir: baseDir);
          if (!context.mounted) return;
          if (count > 0) {
            _toast(context, trArgs('已从 M3U 导入 {0} 个条目', [count]));
            widget.onOpenPlayer();
          }
        } catch (e) {
          if (context.mounted) _toast(context, trArgs('M3U 导入失败：{0}', [e]));
        }
      });

  Future<void> _exportM3u(BuildContext context) =>
      runGuarded('exportM3u', () async {
        if (!c.hasMedia) return;
        try {
          final text = c.exportM3u();
          final path = await FilePicker.platform.saveFile(
            dialogTitle: tr('导出播放列表'),
            fileName: 'lstormplayer-playlist.m3u',
            bytes: utf8.encode(text),
          );
          if (!context.mounted) return;
          if (path != null) {
            try {
              await File(path).writeAsString(text, flush: true);
            } catch (_) {
              // saveFile 在部分平台已自动写入，忽略重复写入失败。
            }
            if (context.mounted) _toast(context, trArgs('播放列表已导出：{0}', [path]));
          }
        } catch (e) {
          if (context.mounted) _toast(context, trArgs('M3U 导出失败：{0}', [e]));
        }
      });

  @override
  Widget build(BuildContext context) {
    return ActiveListenableBuilder(
      listenable: c,
      active: widget.active,
      builder: (context) {
        return c.hasMedia ? _buildPlaylist(context) : _buildWelcome(context);
      },
    );
  }

  /// 移除单个播放项并提示「撤销」；撤销时把该项插回原位置。
  Future<void> _removeWithUndo(BuildContext context, int index, String path) async {
    final messenger = ScaffoldMessenger.of(context);
    await c.removeAt(index);
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(trArgs('已移除：{0}', [c.displayNameFor(path)])),
          action: SnackBarAction(
            label: tr('撤销'),
            onPressed: () => c.insertPathAt(index, path),
          ),
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // 欢迎页
  // ---------------------------------------------------------------------------

  Widget _buildWelcome(BuildContext context) {
    final p = StormPalette.of(context);
    final resumePath = c.latestResumePath;
    final resumeEntry = c.resumeFor(resumePath);
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(24, 28, 24, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              const LstormLogo(size: 92),
              const SizedBox(height: 16),
              Text(
                'LstormPlayer',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr('纯粹 · 本地 · 全格式'),
                style: TextStyle(color: p.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 26),
              Wrap(
                spacing: 14,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  _GradientButton(
                    icon: Icons.folder_open_rounded,
                    label: tr('打开文件'),
                    busy: isBusy('pickFiles'),
                    onTap: () => _pickFiles(context),
                  ),
                  _GhostButton(
                    icon: Icons.create_new_folder_outlined,
                    label: tr('打开文件夹'),
                    busy: isBusy('pickFolder'),
                    onTap: () => _pickFolder(context),
                  ),
                ],
              ),
              if (resumePath.isNotEmpty && resumeEntry != null) ...[
                const SizedBox(height: 24),
                _ResumeCard(
                  name: c.displayNameFor(resumePath),
                  positionMs: resumeEntry.positionMs,
                  durationMs: resumeEntry.durationMs,
                  onTap: () => _openSingle(context, resumePath),
                ),
              ],
              const SizedBox(height: 28),
              _FeatureGrid(palette: p),
              const SizedBox(height: 24),
              Text(
                tr('支持格式（由 libmpv / FFmpeg 提供解码）'),
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final ext in _showcaseFormats)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: p.divider),
                      ),
                      child: Text(
                        ext,
                        style: TextStyle(
                          fontSize: 11,
                          color: p.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 播放列表
  // ---------------------------------------------------------------------------

  Widget _buildPlaylist(BuildContext context) {
    final p = StormPalette.of(context);
    final medias = c.medias;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 8),
          child: _NowPlayingCard(controller: c, onOpenPlayer: onOpenPlayer),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 12, 4),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 2,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.queue_music_rounded, size: 18, color: p.accent),
                  const SizedBox(width: 6),
                  Text(
                    trArgs('播放列表（{0}）', [medias.length]),
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
              IconButton(
                tooltip: tr('添加文件'),
                icon: const Icon(Icons.add_rounded, size: 20),
                onPressed:
                    isBusy('pickFiles') ? null : () => _pickFiles(context),
              ),
              IconButton(
                tooltip: tr('添加文件夹'),
                icon: isBusy('pickFolder')
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.create_new_folder_outlined, size: 20),
                onPressed:
                    isBusy('pickFolder') ? null : () => _pickFolder(context),
              ),
              IconButton(
                tooltip: c.settings.shuffle ? tr('关闭随机播放') : tr('随机播放'),
                icon: Icon(
                  Icons.shuffle_rounded,
                  size: 20,
                  color: c.settings.shuffle ? p.accent : null,
                ),
                onPressed: c.toggleShuffle,
              ),
              PopupMenuButton<String>(
                tooltip: tr('播放列表操作'),
                icon: const Icon(Icons.more_horiz_rounded, size: 20),
                onSelected: (value) async {
                  switch (value) {
                    case 'import':
                      await _importM3u(context);
                    case 'export':
                      await _exportM3u(context);
                    case 'sort_name':
                      await c.sortPlaylist(PlaylistSort.name);
                    case 'sort_path':
                      await c.sortPlaylist(PlaylistSort.path);
                    case 'dedupe':
                      await c.dedupePlaylist();
                    case 'missing':
                      await c.removeMissingFromPlaylist();
                    case 'clear':
                      final ok = await showConfirmDialog(
                        context,
                        title: tr('清空列表'),
                        message: tr('确定要清空当前播放列表吗？'),
                        confirmLabel: tr('清空'),
                      );
                      if (ok) await c.clearPlaylist();
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                      value: 'import', child: Text(tr('导入 M3U 播放列表'))),
                  PopupMenuItem(
                    value: 'export',
                    enabled: medias.isNotEmpty,
                    child: Text(tr('导出为 M3U')),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(value: 'sort_name', child: Text(tr('按文件名排序'))),
                  PopupMenuItem(value: 'sort_path', child: Text(tr('按路径排序'))),
                  PopupMenuItem(value: 'dedupe', child: Text(tr('去除重复项'))),
                  PopupMenuItem(value: 'missing', child: Text(tr('清理失效文件'))),
                  const PopupMenuDivider(),
                  PopupMenuItem(value: 'clear', child: Text(tr('清空列表'))),
                ],
              ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 4),
          child: Row(
            children: [
              Icon(Icons.drag_indicator_rounded,
                  size: 14, color: p.textSecondary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  tr('拖动右侧手柄可调整播放顺序'),
                  style: TextStyle(color: p.textSecondary, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            buildDefaultDragHandles: false,
            itemCount: medias.length,
            onReorder: (oldIndex, newIndex) {
              if (oldIndex < newIndex) newIndex -= 1;
              c.moveInPlaylist(oldIndex, newIndex);
            },
            itemBuilder: (context, index) {
              final path = c.pathAt(index);
              final isCurrent = index == c.currentIndex;
              return Padding(
                key: ValueKey('playlist-$path'),
                padding: const EdgeInsets.only(bottom: 6),
                child: _PlaylistTile(
                  index: index,
                  path: path,
                  name: c.displayNameFor(path),
                  isCurrent: isCurrent,
                  isFavorite: c.isFavorite(path),
                  onTap: () async {
                    await c.jumpTo(index);
                    onOpenPlayer();
                  },
                  onToggleFavorite: () => c.toggleFavorite(path),
                  onRemove: () => _removeWithUndo(context, index, path),
                  dragHandle: ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.drag_handle_rounded,
                        size: 18,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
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
// 子组件
// -----------------------------------------------------------------------------

class _GradientButton extends StatelessWidget {
  const _GradientButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Semantics(
      button: true,
      enabled: !busy,
      label: label,
      child: Opacity(
        opacity: busy ? 0.6 : 1,
        child: Material(
          borderRadius: BorderRadius.circular(StormRadius.pill),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: p.brandGradient),
              borderRadius: BorderRadius.circular(StormRadius.pill),
            ),
            child: InkWell(
              onTap: busy ? null : onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinTouchTarget),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (busy)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      else
                        Icon(icon, color: Colors.white, size: 20),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GhostButton extends StatelessWidget {
  const _GhostButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return OutlinedButton.icon(
      onPressed: busy ? null : onTap,
      icon: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, size: 20),
      label: Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: p.textPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        side: BorderSide(color: p.accent.withValues(alpha: 0.55)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.name,
    required this.positionMs,
    required this.durationMs,
    required this.onTap,
  });

  final String name;
  final int positionMs;
  final int durationMs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final progress =
        durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0) : 0.0;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Material(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.divider),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: p.brandGradient),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('继续播放'),
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          backgroundColor: p.surfaceAlt,
                          color: p.accent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${trArgs('上次看到 {0}', [
                              formatDuration(Duration(milliseconds: positionMs))
                            ])}'
                        ' / ${formatDuration(Duration(milliseconds: durationMs))}',
                        style: TextStyle(color: p.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: p.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid({required this.palette});

  final StormPalette palette;

  // 每次构建时取当前语言文案；不能缓存为 static final，否则切换语言后不会刷新。
  static List<(IconData, String, String)> get _features => [
        (Icons.speed_rounded, tr('全格式硬解'), 'MP4/MKV/RMVB/FLV/TS…'),
        (Icons.subtitles_rounded, tr('同名字幕'), tr('自动匹配 SRT/ASS/双语')),
        (Icons.history_rounded, tr('续播记忆'), tr('下次打开接着看')),
        (Icons.auto_awesome_rounded, tr('画质增强'), tr('色彩/锐化/反交错')),
        (Icons.picture_in_picture_alt_rounded, tr('画中画'), tr('手机端小窗播放')),
        (Icons.touch_app_rounded, tr('手势控制'), tr('亮度/音量/进度')),
      ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.center,
      children: [
        for (final f in _features)
          Container(
            width: 210,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.divider),
            ),
            child: Row(
              children: [
                Icon(f.$1, color: palette.accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.$2,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        f.$3,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _NowPlayingCard extends StatelessWidget {
  const _NowPlayingCard({required this.controller, required this.onOpenPlayer});

  final PlayerController controller;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final player = controller.player;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            p.accent.withValues(alpha: 0.22),
            p.surface,
          ],
        ),
        border: Border.all(color: p.accent.withValues(alpha: 0.35)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(1.0);
          final compact = constraints.maxWidth < 420 || textScale > 1.25;
          final playButton = Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: p.brandGradient),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: p.accent.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: StreamBuilder<bool>(
              stream: player.stream.playing,
              initialData: player.state.playing,
              builder: (context, snap) {
                final playing = snap.data ?? false;
                return IconButton(
                  tooltip: playing ? tr('暂停') : tr('播放'),
                  icon: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                  onPressed: controller.togglePlay,
                );
              },
            ),
          );
          final resume = controller.resumeFor(controller.currentPath);
          final resumeAction = StreamBuilder<bool>(
            stream: player.stream.playing,
            initialData: player.state.playing,
            builder: (context, snap) {
              final playing = snap.data ?? false;
              if (playing || resume == null || resume.positionMs < 5000) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton.icon(
                  onPressed: controller.playFromResume,
                  icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                  label: Text(
                    trArgs('继续上次进度（{0}）', [
                      formatDuration(Duration(milliseconds: resume.positionMs)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              );
            },
          );
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                controller.hasMedia
                    ? controller.displayNameFor(controller.currentPath)
                    : tr('未在播放'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              StreamBuilder<Duration>(
                stream: player.stream.position,
                initialData: player.state.position,
                builder: (context, posSnap) {
                  return StreamBuilder<Duration>(
                    stream: player.stream.duration,
                    initialData: player.state.duration,
                    builder: (context, durSnap) {
                      final pos = posSnap.data ?? Duration.zero;
                      final dur = durSnap.data ?? Duration.zero;
                      final progress = dur.inMilliseconds > 0
                          ? (pos.inMilliseconds / dur.inMilliseconds)
                              .clamp(0.0, 1.0)
                          : 0.0;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 4,
                              backgroundColor: p.surfaceAlt,
                              color: p.accent,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${formatDuration(pos)} / ${formatDuration(dur)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
              resumeAction,
            ],
          );
          final openButton = FilledButton.icon(
            onPressed: onOpenPlayer,
            icon: const Icon(Icons.open_in_full_rounded, size: 16),
            label: Text(tr('进入播放页'), maxLines: 1, overflow: TextOverflow.ellipsis),
            style: FilledButton.styleFrom(
              backgroundColor: p.accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    playButton,
                    const SizedBox(width: 14),
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: 12),
                openButton,
              ],
            );
          }
          return Row(
            children: [
              playButton,
              const SizedBox(width: 14),
              Expanded(child: info),
              const SizedBox(width: 10),
              openButton,
            ],
          );
        },
      ),
    );
  }
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({
    required this.index,
    required this.path,
    required this.name,
    required this.isCurrent,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onRemove,
    this.dragHandle,
  });

  final int index;
  final String path;
  final String name;
  final bool isCurrent;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback onRemove;
  final Widget? dragHandle;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Material(
      color: isCurrent ? p.accent.withValues(alpha: 0.12) : p.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isCurrent ? p.accent.withValues(alpha: 0.5) : p.divider,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Icon(
                  isCurrent
                      ? Icons.graphic_eq_rounded
                      : Icons.play_arrow_outlined,
                  size: 20,
                  color: isCurrent ? p.accent : p.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? p.accent : p.textPrimary,
                        fontSize: 13,
                        fontWeight:
                            isCurrent ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${index + 1} · $path',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isFavorite ? tr('取消收藏') : tr('收藏'),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 18,
                  color: isFavorite ? p.danger : p.textSecondary,
                ),
                onPressed: onToggleFavorite,
              ),
              IconButton(
                tooltip: tr('移除'),
                visualDensity: VisualDensity.compact,
                icon:
                    Icon(Icons.close_rounded, size: 18, color: p.textSecondary),
                onPressed: onRemove,
              ),
              if (dragHandle != null) dragHandle!,
            ],
          ),
        ),
      ),
    );
  }
}
