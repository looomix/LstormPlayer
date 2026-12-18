// ignore_for_file: deprecated_member_use
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/media_formats.dart';
import '../../core/media_scanner.dart';
import '../../core/player_controller.dart';
import '../../core/theme.dart';
import '../../core/l10n/l10n.dart';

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

class _LibraryTabState extends State<LibraryTab> {
  final Map<String, List<String>> _scanned = {};
  final Set<String> _loading = {};
  String _query = '';
  String _sortBy = 'name';

  PlayerController get c => widget.controller;

  void _ensureScanned(List<String> folders) {
    for (final folder in folders) {
      if (!_scanned.containsKey(folder) && !_loading.contains(folder)) {
        _loading.add(folder);
        // 后台 isolate 扫描，避免大目录卡住界面。
        scanMediaFolderInIsolate(folder).then((files) {
          if (!mounted) return;
          setState(() {
            _scanned[folder] = files;
            _loading.remove(folder);
          });
        }).catchError((_) {
          if (!mounted) return;
          setState(() {
            _scanned[folder] = <String>[];
            _loading.remove(folder);
          });
        });
      }
    }
  }

  List<String> _allScannedFiles() {
    final all = <String>[];
    for (final list in _scanned.values) {
      all.addAll(list);
    }
    return all;
  }

  Future<void> _rescan(String folder) async {
    setState(() {
      _scanned.remove(folder);
      _loading.remove(folder);
    });
    _ensureScanned([folder]);
  }

  Future<void> _addFolder() async {
    final dir = await FilePicker.platform.getDirectoryPath();
    if (dir == null) return;
    await c.addLibraryFolder(dir);
  }

  Future<void> _playList(List<String> list, int index) async {
    if (index < 0 || index >= list.length) return;
    await c.openPaths(list, index: index);
    widget.onOpenPlayer();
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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 16, 8),
                child: Row(
                  children: [
                    Text(
                      tr('媒体库'),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    if (folders.isNotEmpty || _allScannedFiles().isNotEmpty) ...[
                      SizedBox(
                        width: 200,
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
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        tooltip: tr('排序方式'),
                        icon: Icon(Icons.sort_rounded,
                            size: 20, color: p.textSecondary),
                        onSelected: (v) => setState(() => _sortBy = v),
                        itemBuilder: (ctx) => [
                          PopupMenuItem(value: 'name', child: Text(tr('按名称'))),
                          PopupMenuItem(value: 'time', child: Text(tr('按修改时间'))),
                          PopupMenuItem(value: 'size', child: Text(tr('按文件大小'))),
                          PopupMenuItem(value: 'path', child: Text(tr('按路径'))),
                        ],
                      ),
                    ],
                    FilledButton.icon(
                      onPressed: _addFolder,
                      icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                      label: Text(tr('添加文件夹')),
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_query.trim().isNotEmpty)
              SliverToBoxAdapter(
                child: _buildSearchResults(context),
              ),
            if (folders.isEmpty && favorites.isEmpty && recent.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.video_library_outlined,
                        size: 64,
                        color: p.textSecondary,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        tr('媒体库还是空的'),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr('添加一个文件夹，自动收录其中的视频与音乐'),
                        style: TextStyle(color: p.textSecondary, fontSize: 13),
                      ),
                      const SizedBox(height: 18),
                      OutlinedButton.icon(
                        onPressed: _addFolder,
                        icon: const Icon(Icons.add_rounded),
                        label: Text(tr('添加文件夹')),
                      ),
                    ],
                  ),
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
                child: _buildFolderCard(context, folder),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        );
      },
    );
  }

  String? _resumeLabel(String path) {
    final e = c.resumeFor(path);
    if (e == null || e.positionMs < 5000) return null;
    return trArgs('看到 {0}', [formatDuration(Duration(milliseconds: e.positionMs))]);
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
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                trArgs('没有匹配「{0}」的媒体', [_query.trim()]),
                style: TextStyle(color: p.textSecondary, fontSize: 13),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < matches.length && i < 80; i++)
                  _MediaRow(
                    path: matches[i],
                    trailingText: _resumeLabel(matches[i]),
                    onTap: () => _playList(matches, i),
                    onFavorite: () => c.toggleFavorite(matches[i]),
                    isFavorite: c.isFavorite(matches[i]),
                  ),
                if (matches.length > 80)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: Text(
                      trArgs('共 {0} 个结果，仅展示前 80 个，请输入更精确的关键词', [matches.length]),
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
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    tr('没有找到可播放的媒体文件'),
                    style: TextStyle(color: p.textSecondary, fontSize: 13),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < files.length && i < 40; i++)
                      _MediaRow(
                        path: files[i],
                        trailingText: _resumeLabel(files[i]),
                        onTap: () => _playList(files, i),
                        onFavorite: () => c.toggleFavorite(files[i]),
                        isFavorite: c.isFavorite(files[i]),
                      ),
                    if (files.length > 40)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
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
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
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
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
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
    required this.onTap,
    this.trailingText,
    this.trailing,
    this.onFavorite,
    this.isFavorite = false,
    this.leadingIcon,
    this.leadingColor,
  });

  final String path;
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
    return InkWell(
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
                    displayNameOf(path),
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
                visualDensity: VisualDensity.compact,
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
    );
  }
}