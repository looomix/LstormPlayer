// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/media_formats.dart';
import '../../core/media_scanner.dart';
import '../../core/player_controller.dart';
import '../../core/theme.dart';
import '../../core/l10n/l10n.dart';
import '../widgets/busy_guard.dart';
import '../widgets/empty_state.dart';

/// 媒体库（P3）：收藏、最近播放、本地文件夹聚合。
class LibraryTab extends StatefulWidget {
  const LibraryTab({
    super.key,
    required this.controller,
    required this.onOpenPlayer,
  });

  final PlayerController controller;
  final VoidCallback onOpenPlayer;

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> with BusyGuard {
  final Map<String, List<String>> _scanned = {};
  final Set<String> _loading = {};
  final Map<String, MediaScanTask> _tasks = {};
  final Map<String, Timer> _scanDebounce = {};
  final List<String> _queue = [];
  int _activeScans = 0;
  static const int _maxConcurrentScans = 2;
  String _query = '';
  String _sortBy = 'name';

  PlayerController get c => widget.controller;

  void _ensureScanned(List<String> folders) {
    // 清理已移除文件夹的缓存与后台任务，释放 isolate 与大列表内存。
    final removed = _scanned.keys.where((f) => !folders.contains(f)).toList();
    for (final folder in removed) {
      _scanned.remove(folder);
    }
    final stale = _tasks.keys.where((f) => !folders.contains(f)).toList();
    for (final folder in stale) {
      _tasks.remove(folder)?.cancel();
      _loading.remove(folder);
    }
    for (final folder in folders) {
      if (!_scanned.containsKey(folder) &&
          !_tasks.containsKey(folder) &&
          !_queue.contains(folder)) {
        _queue.add(folder);
      }
    }
    _pumpQueue();
  }

  void _scheduleScan(String folder) {
    _scanDebounce.remove(folder)?.cancel();
    _scanDebounce[folder] = Timer(const Duration(milliseconds: 120), () {
      _scanDebounce.remove(folder);
      if (!mounted || !c.libraryFolders.contains(folder)) return;
      if (!_scanned.containsKey(folder) &&
          !_tasks.containsKey(folder) &&
          !_queue.contains(folder)) {
        _queue.add(folder);
      }
      _pumpQueue();
    });
  }

  void _pumpQueue() {
    while (_activeScans < _maxConcurrentScans && _queue.isNotEmpty) {
      final folder = _queue.removeAt(0);
      if (_scanned.containsKey(folder) ||
          _tasks.containsKey(folder) ||
          !c.libraryFolders.contains(folder)) {
        continue;
      }
      _startScan(folder);
    }
  }

  void _startScan(String folder) {
    _activeScans++;
    _loading.add(folder);
    final task = startMediaFolderScan(folder);
    _tasks[folder] = task;
    task.future.then((files) {
      if (!mounted || _tasks[folder] != task || task.isCancelled) return;
      setState(() {
        _scanned[folder] = files;
        _loading.remove(folder);
        _tasks.remove(folder);
      });
    }).catchError((_) {
      if (!mounted || _tasks[folder] != task) return;
      setState(() {
        _scanned[folder] = <String>[];
        _loading.remove(folder);
        _tasks.remove(folder);
      });
    }).whenComplete(() {
      // 被取消的旧任务不能清掉同一文件夹新任务的加载状态。
      if (_tasks[folder] == task) {
        _tasks.remove(folder);
        _loading.remove(folder);
      }
      if (_activeScans > 0) _activeScans--;
      if (mounted) _pumpQueue();
    });
  }

  @override
  void dispose() {
    for (final task in _tasks.values) {
      task.cancel();
    }
    _tasks.clear();
    for (final t in _scanDebounce.values) {
      t.cancel();
    }
    _scanDebounce.clear();
    _queue.clear();
    super.dispose();
  }

  List<String> _allScannedFiles() {
    final all = <String>[];
    for (final list in _scanned.values) {
      all.addAll(list);
    }
    return all;
  }

  Future<void> _rescan(String folder) async {
    _scanDebounce.remove(folder)?.cancel();
    _queue.remove(folder);
    _tasks.remove(folder)?.cancel();
    _loading.remove(folder);
    if (mounted) setState(() => _scanned.remove(folder));
    _scheduleScan(folder);
  }

  Future<void> _addFolder() => runGuarded('addFolder', () async {
        final dir = await FilePicker.platform.getDirectoryPath();
        if (dir == null) return;
        await c.addLibraryFolder(dir);
        if (!mounted) return;
        _scheduleScan(dir);
      });

  Future<void> _playList(List<String> list, int index) async {
    if (index < 0 || index >= list.length) return;
    await c.openPaths(list, index: index);
    if (mounted) widget.onOpenPlayer();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final p = StormPalette.of(context);
        final folders = c.libraryFolders;
        _ensureScanned(folders);
        final favorites = c.favorites.toList()..sort();
        final recent = c.recentPaths;

        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _buildHeader(context, p, folders),
            ),
            if (_query.trim().isNotEmpty)
              SliverToBoxAdapter(
                child: _buildSearchResults(context),
              ),
            if (folders.isEmpty && favorites.isEmpty && recent.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: StormEmptyState(
                  icon: Icons.video_library_outlined,
                  title: tr('媒体库还是空的'),
                  message: tr('添加一个文件夹，自动收录其中的视频与音乐'),
                  actionLabel: isBusy('addFolder') ? tr('扫描中…') : tr('添加文件夹'),
                  actionIcon: Icons.add_rounded,
                  onAction: isBusy('addFolder') ? null : _addFolder,
                ),
              ),
            if (recent.isNotEmpty)
              SliverToBoxAdapter(
                child: _Section(
                  title: tr('最近播放'),
                  icon: Icons.history_rounded,
                  trailing: TextButton(
                    onPressed: c.clearRecent,
                    child: Text(tr('清空')),
                  ),
                  child: Column(
                    children: [
                      for (final path in recent.take(8))
                        _MediaRow(
                          path: path,
                          name: c.displayNameFor(path),
                          trailingText: _resumeLabel(path),
                          onTap: () => _playList([path], 0),
                        ),
                    ],
                  ),
                ),
              ),
            if (favorites.isNotEmpty)
              SliverToBoxAdapter(
                child: _Section(
                  title: trArgs('我的收藏（{0}）', [favorites.length]),
                  icon: Icons.favorite_rounded,
                  child: Column(
                    children: [
                      for (final path in favorites.take(30))
                        _MediaRow(
                          path: path,
                          name: c.displayNameFor(path),
                          leadingIcon: Icons.favorite_rounded,
                          leadingColor: p.danger,
                          onTap: () => _playList([path], 0),
                          trailing: IconButton(
                            tooltip: tr('取消收藏'),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: p.textSecondary,
                            ),
                            onPressed: () => c.toggleFavorite(path),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            for (final folder in folders)
              SliverToBoxAdapter(
                child: RepaintBoundary(
                  key: ValueKey<String>('folder-$folder'),
                  child: _buildFolderCard(context, folder),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    StormPalette p,
    List<String> folders,
  ) {
    final showSearch = folders.isNotEmpty || _allScannedFiles().isNotEmpty;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 680;
          return Wrap(
            spacing: 8,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                tr('媒体库'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (showSearch)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: compact ? constraints.maxWidth : 230,
                  ),
                  child: TextField(
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: tr('搜索媒体…'),
                      hintStyle: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: p.textSecondary,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide(color: p.divider),
                      ),
                    ),
                    style: TextStyle(color: p.textPrimary, fontSize: 13),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
              if (showSearch)
                PopupMenuButton<String>(
                  tooltip: tr('排序方式'),
                  icon: Icon(
                    Icons.sort_rounded,
                    size: 20,
                    color: p.textSecondary,
                  ),
                  onSelected: (v) => setState(() => _sortBy = v),
                  itemBuilder: (ctx) => [
                    PopupMenuItem(value: 'name', child: Text(tr('按名称'))),
                    PopupMenuItem(value: 'time', child: Text(tr('按修改时间'))),
                    PopupMenuItem(value: 'size', child: Text(tr('按文件大小'))),
                    PopupMenuItem(value: 'path', child: Text(tr('按路径'))),
                  ],
                ),
              Semantics(
                button: true,
                enabled: !isBusy('addFolder'),
                child: FilledButton.icon(
                  onPressed: isBusy('addFolder') ? null : _addFolder,
                  icon: isBusy('addFolder')
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: Text(tr('添加文件夹')),
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(48, 48),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String? _resumeLabel(String path) {
    final e = c.resumeFor(path);
    if (e == null || e.positionMs < 5000) return null;
    return trArgs(
        '看到 {0}', [formatDuration(Duration(milliseconds: e.positionMs))]);
  }

  Widget _buildSearchResults(BuildContext context) {
    final p = StormPalette.of(context);
    final matches = filterAndSortMedia(
      _allScannedFiles(),
      query: _query,
      sortBy: _sortBy,
    );
    return _Section(
      title: trArgs('搜索结果（{0}）', [matches.length]),
      icon: Icons.search_rounded,
      child: matches.isEmpty
          ? StormEmptyState(
              compact: true,
              icon: Icons.search_off_rounded,
              title: trArgs('没有匹配「{0}」的媒体', [_query.trim()]),
              message: tr('试试更短的关键词，或清除搜索查看全部媒体'),
            )
          : Column(
              children: [
                for (var i = 0; i < matches.length && i < 80; i++)
                  _MediaRow(
                    path: matches[i],
                    name: c.displayNameFor(matches[i]),
                    trailingText: _resumeLabel(matches[i]),
                    onTap: () => _playList(matches, i),
                    onFavorite: () => c.toggleFavorite(matches[i]),
                    isFavorite: c.isFavorite(matches[i]),
                  ),
                if (matches.length > 80)
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 12),
                    child: Text(
                      trArgs(
                          '共 {0} 个结果，仅展示前 80 个，请输入更精确的关键词', [matches.length]),
                      style: TextStyle(color: p.textSecondary, fontSize: 12),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildFolderCard(BuildContext context, String folder) {
    final p = StormPalette.of(context);
    final rawFiles = _scanned[folder];
    final loading = _loading.contains(folder) || rawFiles == null;
    final files = rawFiles == null
        ? const <String>[]
        : filterAndSortMedia(rawFiles, sortBy: _sortBy);
    final folderName = folder
            .replaceAll('\\', '/')
            .split('/')
            .where((s) => s.isNotEmpty)
            .lastOrNull ??
        folder;

    return _Section(
      title: folderName,
      icon: Icons.folder_rounded,
      subtitle: folder,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: tr('刷新'),
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: () => _rescan(folder),
          ),
          IconButton(
            tooltip: tr('移除文件夹'),
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
            onPressed: () {
              setState(() => _scanned.remove(folder));
              c.removeLibraryFolder(folder);
            },
          ),
        ],
      ),
      child: loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              ),
            )
          : files.isEmpty
              ? StormEmptyState(
                  compact: true,
                  icon: Icons.videocam_off_outlined,
                  title: tr('没有找到可播放的媒体文件'),
                )
              : Column(
                  children: [
                    for (var i = 0; i < files.length && i < 40; i++)
                      _MediaRow(
                        path: files[i],
                        name: c.displayNameFor(files[i]),
                        trailingText: _resumeLabel(files[i]),
                        onTap: () => _playList(files, i),
                        onFavorite: () => c.toggleFavorite(files[i]),
                        isFavorite: c.isFavorite(files[i]),
                      ),
                    if (files.length > 40)
                      Padding(
                        padding:
                            const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            trArgs('共 {0} 个文件，仅展示前 40 个', [files.length]),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 6),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 6, 6),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
            Divider(height: 1, color: p.divider),
            child,
          ],
        ),
      ),
    );
  }
}

class _MediaRow extends StatelessWidget {
  const _MediaRow({
    required this.path,
    required this.name,
    required this.onTap,
    this.trailingText,
    this.trailing,
    this.onFavorite,
    this.isFavorite = false,
    this.leadingIcon,
    this.leadingColor,
  });

  final String path;
  final String name;
  final VoidCallback onTap;
  final String? trailingText;
  final Widget? trailing;
  final VoidCallback? onFavorite;
  final bool isFavorite;
  final IconData? leadingIcon;
  final Color? leadingColor;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final ext = extensionOf(path);
    return RepaintBoundary(
      key: ValueKey<String>('media-$path'),
      child: Semantics(
        button: true,
        label: trailingText == null ? name : '$name，$trailingText',
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    leadingIcon ??
                        (kAudioExtensions.contains(ext)
                            ? Icons.music_note_rounded
                            : Icons.movie_outlined),
                    size: 18,
                    color: leadingColor ?? p.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (trailingText != null)
                        Text(
                          trailingText!,
                          style: TextStyle(color: p.accent, fontSize: 11),
                        ),
                    ],
                  ),
                ),
                if (onFavorite != null)
                  IconButton(
                    tooltip: isFavorite ? tr('取消收藏') : tr('收藏'),
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: Icon(
                      isFavorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 18,
                      color: isFavorite ? p.danger : p.textSecondary,
                    ),
                    onPressed: onFavorite,
                  ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
