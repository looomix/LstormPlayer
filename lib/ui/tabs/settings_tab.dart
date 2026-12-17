// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/legal.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../core/theme.dart';
import '../widgets/storm_logo.dart';

/// 设置页（P3 皮肤 / P1 字幕与续播 / P4 画质增强）。
class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key, required this.controller});

  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final s = controller.settings;
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 40),
          children: [
            Text(
              '设置',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            _SectionCard(
              title: '播放',
              icon: Icons.play_circle_outline_rounded,
              children: [
                _SwitchRow(
                  title: '续播记忆',
                  subtitle: '再次打开同一媒体时，自动回到上次看到的位置',
                  value: s.resumePlayback,
                  onChanged: (v) => controller
                      .updateSettings(s.copyWith(resumePlayback: v)),
                ),
                _SwitchRow(
                  title: '自动加载同名字幕',
                  subtitle: '播放时自动匹配同目录下的同名 SRT / ASS / 双语字幕',
                  value: s.autoSubtitle,
                  onChanged: (v) =>
                      controller.updateSettings(s.copyWith(autoSubtitle: v)),
                ),
                ListTile(
                  dense: true,
                  leading: Icon(Icons.delete_outline_rounded, color: p.accent),
                  title: const Text('清除全部续播记录'),
                  trailing: TextButton(
                    onPressed: () async {
                      await controller.clearResumeHistory();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('续播记录已清除')),
                      );
                    },
                    child: const Text('清除'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: '字幕',
              icon: Icons.subtitles_rounded,
              children: [
                _SliderRow(
                  label: '字幕字号',
                  valueText: '${s.subtitleFontSize.round()}',
                  min: 14,
                  max: 44,
                  divisions: 30,
                  value: s.subtitleFontSize.clamp(14, 44).toDouble(),
                  onChanged: controller.setSubtitleFontSize,
                ),
                _SliderRow(
                  label: '字幕位置（距底部）',
                  valueText: '${s.subtitleBottom.round()}',
                  min: 24,
                  max: 260,
                  divisions: 59,
                  value: s.subtitleBottom.clamp(24, 260).toDouble(),
                  onChanged: controller.setSubtitleBottom,
                ),
                _SliderRow(
                  label: '字幕延迟',
                  valueText: '${(s.subtitleDelayMs / 1000).toStringAsFixed(1)} 秒',
                  min: -10,
                  max: 10,
                  divisions: 200,
                  value: (s.subtitleDelayMs / 1000).clamp(-10, 10).toDouble(),
                  onChanged: (v) => controller.setSubtitleDelayMs(v * 1000),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: controller.resetSubtitleStyle,
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      label: const Text('恢复默认字幕样式'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: '画质增强',
              icon: Icons.auto_awesome_rounded,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in kVideoPresets)
                        ChoiceChip(
                          label: Text(preset.label),
                          selected: s.presetId == preset.id,
                          onSelected: (_) =>
                              controller.applyVideoPreset(preset),
                        ),
                      if (s.presetId == 'custom')
                        ChoiceChip(
                          label: const Text('自定义'),
                          selected: true,
                          onSelected: (_) {},
                        ),
                    ],
                  ),
                ),
                _SliderRow(
                  label: '亮度',
                  valueText: s.brightness.round().toString(),
                  min: -50,
                  max: 50,
                  divisions: 100,
                  value: s.brightness.clamp(-50, 50).toDouble(),
                  onChanged: (v) => controller
                      .updateSettings(s.copyWith(brightness: v.roundToDouble())),
                ),
                _SliderRow(
                  label: '对比度',
                  valueText: s.contrast.round().toString(),
                  min: -50,
                  max: 50,
                  divisions: 100,
                  value: s.contrast.clamp(-50, 50).toDouble(),
                  onChanged: (v) => controller
                      .updateSettings(s.copyWith(contrast: v.roundToDouble())),
                ),
                _SliderRow(
                  label: '饱和度',
                  valueText: s.saturation.round().toString(),
                  min: -50,
                  max: 50,
                  divisions: 100,
                  value: s.saturation.clamp(-50, 50).toDouble(),
                  onChanged: (v) => controller
                      .updateSettings(s.copyWith(saturation: v.roundToDouble())),
                ),
                _SliderRow(
                  label: '伽马',
                  valueText: s.gamma.round().toString(),
                  min: -50,
                  max: 50,
                  divisions: 100,
                  value: s.gamma.clamp(-50, 50).toDouble(),
                  onChanged: (v) => controller
                      .updateSettings(s.copyWith(gamma: v.roundToDouble())),
                ),
                _SliderRow(
                  label: '锐化',
                  valueText: s.sharpen.toStringAsFixed(2),
                  min: 0,
                  max: 1,
                  divisions: 20,
                  value: s.sharpen.clamp(0, 1).toDouble(),
                  onChanged: (v) => controller
                      .updateSettings(s.copyWith(sharpen: (v * 100).round() / 100)),
                ),
                _SwitchRow(
                  title: '反交错',
                  subtitle: '改善隔行扫描的老旧 DVD / TS 片源',
                  value: s.deinterlace,
                  onChanged: (v) =>
                      controller.updateSettings(s.copyWith(deinterlace: v)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    children: [
                      Text(
                        '参数实时作用于 libmpv 渲染管线，播放中立即生效',
                        style: TextStyle(color: p.textSecondary, fontSize: 12),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: controller.resetVideoEnhancement,
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('复位'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: '外观皮肤',
              icon: Icons.palette_outlined,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final skin in StormPalette.all)
                        _SkinCard(
                          palette: skin,
                          selected: s.skinId == skin.id,
                          onTap: () => controller.setSkin(skin.id),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: '关于',
              icon: Icons.info_outline_rounded,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const StormLogo(size: 44),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$kAppName v$kAppVersion',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$kAppTagline · Flutter + libmpv',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '一套 Dart 代码覆盖 Android 与桌面端（Windows / macOS / Linux）。'
                        '本软件为独立开发的开源项目，与暴风影音原权利人无任何关联，'
                        '未包含原软件的任何代码、皮肤或图标素材。',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => _showDisclaimer(context),
                        icon: const Icon(Icons.gavel_rounded, size: 18),
                        label: const Text('查看完整免责声明'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _showDisclaimer(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('免责声明'),
        content: const SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Text(
              '$kDisclaimerZh\n\n$kDisclaimerEn',
              style: TextStyle(fontSize: 12.5, height: 1.6),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('我已阅读'),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                Icon(icon, size: 18, color: p.accent),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: p.divider),
          ...children,
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return SwitchListTile(
      dense: true,
      title: Text(title, style: TextStyle(color: p.textPrimary, fontSize: 14)),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: p.textSecondary, fontSize: 12),
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueText,
    required this.min,
    required this.max,
    required this.divisions,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double min;
  final double max;
  final int divisions;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final safe = value.clamp(min, max).toDouble();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 12, 0),
      child: Row(
        children: [
          SizedBox(
            width: 128,
            child: Text(
              label,
              style: TextStyle(color: p.textPrimary, fontSize: 13),
            ),
          ),
          Expanded(
            child: Slider(
              min: min,
              max: max,
              divisions: divisions,
              value: safe,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              valueText,
              textAlign: TextAlign.right,
              style: TextStyle(color: p.textSecondary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkinCard extends StatelessWidget {
  const _SkinCard({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final StormPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = StormPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 176,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? current.accent : current.divider,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 34,
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.divider),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 6),
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: palette.brandGradient,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Container(
                            height: 5,
                            decoration: BoxDecoration(
                              color: palette.textSecondary.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  palette.label,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (selected)
                  Icon(Icons.check_circle_rounded, size: 16, color: palette.accent),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              palette.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 10.5,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}