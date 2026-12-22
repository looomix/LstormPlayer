// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import '../../core/player_controller.dart';
import '../../core/l10n/l10n.dart';

/// 轨道面板的返回值：去选外挂字幕，或打开画面/字幕设置。
enum TrackSheetResult { pickSubtitle, openDisplaySettings }

/// 音轨 / 字幕轨道选择面板（底部弹窗内容）。
class TrackSheet extends StatelessWidget {
  const TrackSheet({
    super.key,
    required this.controller,
    required this.subtitle,
  });

  final PlayerController controller;
  final bool subtitle;

  @override
  Widget build(BuildContext context) {
    final player = controller.player;
    return StreamBuilder<Tracks>(
      stream: player.stream.tracks,
      initialData: player.state.tracks,
      builder: (context, snapshot) {
        final tracks = snapshot.data ?? const Tracks();
        final current = player.state.track;
        final children = <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 8),
            child: Row(
              children: [
                Icon(
                  subtitle ? Icons.subtitles_rounded : Icons.audiotrack_rounded,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  subtitle ? tr('字幕轨道') : tr('音轨'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ];

        if (subtitle) {
          final currentId = current.subtitle.id;
          if (tracks.subtitle.isNotEmpty) {
            children.add(
              _TrackTile(
                label: tr('关闭字幕'),
                selected: currentId == 'no',
                onTap: () {
                  controller.disableSubtitle();
                  Navigator.of(context).pop();
                },
              ),
            );
          }
          for (var i = 0; i < tracks.subtitle.length; i++) {
            final track = tracks.subtitle[i];
            children.add(
              _TrackTile(
                label: _label(track.id, track.title, track.language, track.codec, i),
                selected: track.id == currentId,
                onTap: () {
                  controller.selectSubtitleTrack(track);
                  Navigator.of(context).pop();
                },
              ),
            );
          }
          children.add(const Divider(height: 1));
          children.add(
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: Text(tr('加载外挂字幕…')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  Navigator.of(context).pop(TrackSheetResult.pickSubtitle),
            ),
          );
          children.add(
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: Text(tr('字幕样式与延迟…')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context)
                  .pop(TrackSheetResult.openDisplaySettings),
            ),
          );
        } else {
          final currentId = current.audio.id;
          for (var i = 0; i < tracks.audio.length; i++) {
            final track = tracks.audio[i];
            children.add(
              _TrackTile(
                label: _label(track.id, track.title, track.language, track.codec, i),
                selected: track.id == currentId,
                onTap: () {
                  controller.selectAudioTrack(track);
                  Navigator.of(context).pop();
                },
              ),
            );
          }
          if (tracks.audio.isEmpty) {
            children.add(
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(tr('当前媒体没有可切换的音轨')),
              ),
            );
          }
        }

        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: children,
          ),
        );
      },
    );
  }

  static String _label(
    String id,
    String? title,
    String? language,
    String? codec,
    int index,
  ) {
    if (id == 'auto') return tr('自动选择');
    if (id == 'no') return tr('关闭');
    final parts = [title, language, codec]
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .join(' · ');
    return parts.isEmpty ? trArgs('轨道 {0}', [index + 1]) : parts;
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: onTap,
    );
  }
}