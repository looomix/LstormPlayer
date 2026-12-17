// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../core/theme.dart';

/// 画面与字幕快捷设置面板的返回值。
enum DisplaySheetResult { pickSubtitle }

/// 播放页内的「画面与字幕」快捷设置（P4 画质增强 + P1 字幕调节 + AB 循环）。
class VideoSettingsSheet extends StatelessWidget {
  const VideoSettingsSheet({
    super.key,
    required this.controller,
    this.initialTab = 0,
  });

  final PlayerController controller;
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 8, 0),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, size: 20, color: p.accent),
                const SizedBox(width: 8),
                Text(
                  '画面与字幕',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: '关闭',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          TabBar(
            labelColor: p.accent,
            unselectedLabelColor: p.textSecondary,
            indicatorColor: p.accent,
            tabs: const [
              Tab(text: '画面增强'),
              Tab(text: '字幕'),
            ],
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                return TabBarView(
                  children: [
                    _buildVideoTab(context),
                    _buildSubtitleTab(context),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 画面增强
  // ---------------------------------------------------------------------------

  Widget _buildVideoTab(BuildContext context) {
    final p = StormPalette.of(context);
    final s = controller.settings;
    final abStart = controller.abStart;
    final abEnd = controller.abEnd;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in kVideoPresets)
              ChoiceChip(
                label: Text(preset.label),
                selected: s.presetId == preset.id,
                onSelected: (_) => controller.applyVideoPreset(preset),
              ),
            if (s.presetId == 'custom')
              const ChoiceChip(
                label: Text('自定义'),
                selected: true,
                onSelected: null,
              ),
          ],
        ),
        const SizedBox(height: 8),
        _SheetSlider(
          label: '亮度',
          value: s.brightness.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.brightness.round().toString(),
          onChanged: (v) => controller.updateSettings(
            s.copyWith(brightness: v.roundToDouble()),
          ),
        ),
        _SheetSlider(
          label: '对比度',
          value: s.contrast.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.contrast.round().toString(),
          onChanged: (v) => controller.updateSettings(
            s.copyWith(contrast: v.roundToDouble()),
          ),
        ),
        _SheetSlider(
          label: '饱和度',
          value: s.saturation.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.saturation.round().toString(),
          onChanged: (v) => controller.updateSettings(
            s.copyWith(saturation: v.roundToDouble()),
          ),
        ),
        _SheetSlider(
          label: '伽马',
          value: s.gamma.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.gamma.round().toString(),
          onChanged: (v) => controller.updateSettings(
            s.copyWith(gamma: v.roundToDouble()),
          ),
        ),
        _SheetSlider(
          label: '锐化',
          value: s.sharpen.clamp(0, 1).toDouble(),
          min: 0,
          max: 1,
          valueText: s.sharpen.toStringAsFixed(2),
          onChanged: (v) => controller.updateSettings(
            s.copyWith(sharpen: (v * 100).round() / 100),
          ),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            '反交错',
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          subtitle: Text(
            '改善隔行扫描片源（DVD / 老电视录制）',
            style: TextStyle(color: p.textSecondary, fontSize: 11),
          ),
          value: s.deinterlace,
          onChanged: (v) =>
              controller.updateSettings(s.copyWith(deinterlace: v)),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.surfaceAlt.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.repeat_rounded, size: 16, color: p.accent),
                  const SizedBox(width: 6),
                  Text(
                    'AB 片段循环',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (abStart != null || abEnd != null)
                    TextButton(
                      onPressed: controller.clearAbLoop,
                      child: const Text('清除'),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'A 点：${abStart == null ? '未设置' : formatDuration(abStart)}'
                '    B 点：${abEnd == null ? '未设置' : formatDuration(abEnd)}',
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: controller.markAbStart,
                      icon: const Icon(Icons.flag_outlined, size: 16),
                      label: const Text('设为 A 点'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: controller.markAbEnd,
                      icon: const Icon(Icons.flag_rounded, size: 16),
                      label: const Text('设为 B 点'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: controller.resetVideoEnhancement,
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text('恢复默认画质'),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 字幕
  // ---------------------------------------------------------------------------

  Widget _buildSubtitleTab(BuildContext context) {
    final p = StormPalette.of(context);
    final s = controller.settings;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _SheetSlider(
          label: '字号',
          value: s.subtitleFontSize.clamp(14, 44).toDouble(),
          min: 14,
          max: 44,
          valueText: '${s.subtitleFontSize.round()}',
          onChanged: controller.setSubtitleFontSize,
        ),
        _SheetSlider(
          label: '距底部',
          value: s.subtitleBottom.clamp(24, 260).toDouble(),
          min: 24,
          max: 260,
          valueText: '${s.subtitleBottom.round()}',
          onChanged: controller.setSubtitleBottom,
        ),
        _SheetSlider(
          label: '延迟',
          value: (s.subtitleDelayMs / 1000).clamp(-10, 10).toDouble(),
          min: -10,
          max: 10,
          valueText: '${(s.subtitleDelayMs / 1000).toStringAsFixed(1)}s',
          onChanged: (v) => controller.setSubtitleDelayMs(v * 1000),
        ),
        const SizedBox(height: 4),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(Icons.folder_open_rounded, color: p.accent),
          title: Text(
            '加载外挂字幕…',
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () =>
              Navigator.of(context).pop(DisplaySheetResult.pickSubtitle),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(Icons.subtitles_off_rounded, color: p.accent),
          title: Text(
            '关闭字幕',
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          onTap: () {
            controller.disableSubtitle();
            Navigator.of(context).pop();
          },
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: controller.resetSubtitleStyle,
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text('恢复默认字幕样式'),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '提示：字幕延迟为正数表示字幕延后出现；支持 SRT / ASS / SSA / VTT / SMI 等格式。',
          style: TextStyle(color: p.textSecondary, fontSize: 11, height: 1.5),
        ),
      ],
    );
  }
}

class _SheetSlider extends StatelessWidget {
  const _SheetSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.valueText,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String valueText;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final safe = value.clamp(min, max).toDouble();
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
        ),
        Expanded(
          child: Slider(
            min: min,
            max: max,
            value: safe,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 52,
          child: Text(
            valueText,
            textAlign: TextAlign.right,
            style: TextStyle(color: p.textSecondary, fontSize: 12),
          ),
        ),
      ],
    );
  }
}