// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../core/theme.dart';
import '../../core/l10n/l10n.dart';
import 'storm_select.dart';

/// 画面 / 音频 / 字幕快捷设置面板的返回值。
enum DisplaySheetResult { pickSubtitle, pickSecondarySubtitle }

/// 播放页内的「画面、音频与字幕」快捷设置面板。
class VideoSettingsSheet extends StatelessWidget {
  const VideoSettingsSheet({
    super.key,
    required this.controller,
    this.initialTab = 0,
  });

  final PlayerController controller;
  final int initialTab;

  static const List<String> _subtitleColors = [
    'FFFFFF',
    'FFE082',
    '80D8FF',
    'A5D6A7',
    'FFAB91',
    'F48FB1',
  ];

  /// 重置类操作：执行后给出带「撤销」的提示，撤销即恢复操作前的设置。
  void _resetWithUndo(
    BuildContext context, {
    required VoidCallback reset,
    required String message,
  }) {
    final before = controller.settings;
    reset();
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(
            label: tr('撤销'),
            onPressed: () => controller.updateSettings(before),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab.clamp(0, 2),
      // 面板内部自带 ScaffoldMessenger / Scaffold，让「撤销」SnackBar 显示在弹层之上，
      // 而不是被弹层遮挡在下层页面的 Scaffold 里。
      child: ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Column(
            children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 8, 0),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, size: 20, color: p.accent),
                const SizedBox(width: 8),
                Text(
                  tr('画面 · 音频 · 字幕'),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: tr('关闭'),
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
            tabs: [
              Tab(text: tr('画面')),
              Tab(text: tr('音频')),
              Tab(text: tr('字幕')),
            ],
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                return TabBarView(
                  children: [
                    _buildVideoTab(context),
                    _buildAudioTab(context),
                    _buildSubtitleTab(context),
                  ],
                );
              },
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 画面
  // ---------------------------------------------------------------------------

  Widget _buildVideoTab(BuildContext context) {
    final p = StormPalette.of(context);
    final s = controller.settings;
    final abStart = controller.abStart;
    final abEnd = controller.abEnd;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
      children: [
        _GroupTitle(tr('画质预设')),
        StormSelectField<String>(
          value: kVideoPresets.any((e) => e.id == s.presetId) ||
                  s.presetId == 'custom'
              ? s.presetId
              : kVideoPresets.first.id,
          items: [
            for (final preset in kVideoPresets)
              DropdownMenuItem(
                value: preset.id,
                child: Text(
                  tr(preset.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (s.presetId == 'custom')
              DropdownMenuItem(
                value: 'custom',
                enabled: false,
                child: Text(
                  tr('自定义'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v == null || v == s.presetId) return;
            for (final preset in kVideoPresets) {
              if (preset.id == v) {
                controller.applyVideoPreset(preset);
                break;
              }
            }
          },
        ),
        const SizedBox(height: 8),
        _SheetSlider(
          label: tr('亮度'),
          value: s.brightness.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.brightness.round().toString(),
          onChanged: (v) => controller
              .updateSettings(s.copyWith(brightness: v.roundToDouble())),
        ),
        _SheetSlider(
          label: tr('对比度'),
          value: s.contrast.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.contrast.round().toString(),
          onChanged: (v) => controller
              .updateSettings(s.copyWith(contrast: v.roundToDouble())),
        ),
        _SheetSlider(
          label: tr('饱和度'),
          value: s.saturation.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.saturation.round().toString(),
          onChanged: (v) => controller
              .updateSettings(s.copyWith(saturation: v.roundToDouble())),
        ),
        _SheetSlider(
          label: tr('伽马'),
          value: s.gamma.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.gamma.round().toString(),
          onChanged: (v) =>
              controller.updateSettings(s.copyWith(gamma: v.roundToDouble())),
        ),
        _SheetSlider(
          label: tr('色相'),
          value: s.hue.clamp(-50, 50).toDouble(),
          min: -50,
          max: 50,
          valueText: s.hue.round().toString(),
          onChanged: (v) =>
              controller.updateSettings(s.copyWith(hue: v.roundToDouble())),
        ),
        _SheetSlider(
          label: tr('锐化'),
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
            tr('反交错'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          subtitle: Text(
            tr('改善隔行扫描片源（DVD / 老电视录制）'),
            style: TextStyle(color: p.textSecondary, fontSize: 11),
          ),
          value: s.deinterlace,
          onChanged: (v) =>
              controller.updateSettings(s.copyWith(deinterlace: v)),
        ),
        const SizedBox(height: 6),
        _GroupTitle(tr('画面比例与旋转')),
        StormSelectField<String>(
          value: kAspectModes.any((e) => e.id == s.aspectMode)
              ? s.aspectMode
              : 'auto',
          items: [
            for (final mode in kAspectModes)
              DropdownMenuItem(
                value: mode.id,
                child: Text(
                  tr(mode.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null && v != s.aspectMode) {
              controller.setAspectMode(v);
            }
          },
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ActionChip(
            avatar: const Icon(Icons.rotate_right_rounded, size: 16),
            label: Text(trArgs('旋转 90°（当前 {0}°）', [controller.rotation])),
            onPressed: controller.rotateVideo,
          ),
        ),
        const SizedBox(height: 10),
        _GroupTitle(tr('HDR / 色调映射')),
        StormSelectField<String>(
          value:
              kToneMappingModes.contains(s.toneMapping) ? s.toneMapping : 'off',
          items: [
            for (final mode in kToneMappingOptions)
              DropdownMenuItem(
                value: mode.$1,
                child: Text(
                  tr(mode.$2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null && v != s.toneMapping) {
              controller.setToneMapping(v);
            }
          },
        ),
        const SizedBox(height: 10),
        _GroupTitle(tr('着色器预设（GLSL）')),
        StormSelectField<String>(
          value: kShaderPresets.any((e) => e.id == s.shaderPreset)
              ? s.shaderPreset
              : 'off',
          items: [
            for (final preset in kShaderPresets)
              DropdownMenuItem(
                value: preset.id,
                child: Text(
                  tr(preset.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null && v != s.shaderPreset) {
              controller.setShaderPreset(v);
            }
          },
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            tr('帧同步 / 运动补帧'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          subtitle: Text(
            tr('video-sync=display-resample + interpolation，改善高速运动画面抖动'),
            style: TextStyle(color: p.textSecondary, fontSize: 11),
          ),
          value: s.frameSync,
          onChanged: controller.setFrameSync,
        ),
        const SizedBox(height: 6),
        _GroupTitle(tr('AB 片段循环')),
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
                  Expanded(
                    child: Text(
                      '${tr('A 点')}：${abStart == null ? tr('未设置') : formatDuration(abStart)}'
                      '    ${tr('B 点')}：${abEnd == null ? tr('未设置') : formatDuration(abEnd)}',
                      style: TextStyle(color: p.textSecondary, fontSize: 12),
                    ),
                  ),
                  if (abStart != null || abEnd != null)
                    TextButton(
                      onPressed: controller.clearAbLoop,
                      child: Text(tr('清除')),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: controller.markAbStart,
                      icon: const Icon(Icons.flag_outlined, size: 16),
                      label: Text(tr('设为 A 点')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: controller.markAbEnd,
                      icon: const Icon(Icons.flag_rounded, size: 16),
                      label: Text(tr('设为 B 点')),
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
            onPressed: () => _resetWithUndo(
              context,
              reset: controller.resetVideoEnhancement,
              message: tr('已复位画质增强参数'),
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: Text(tr('恢复默认画质')),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 音频
  // ---------------------------------------------------------------------------

  Widget _buildAudioTab(BuildContext context) {
    final p = StormPalette.of(context);
    final s = controller.settings;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
      children: [
        _SheetSlider(
          label: tr('音频延迟'),
          value: (s.audioDelayMs / 1000).clamp(-10, 10).toDouble(),
          min: -10,
          max: 10,
          valueText: '${(s.audioDelayMs / 1000).toStringAsFixed(2)}s',
          onChanged: (v) => controller.setAudioDelayMs(v * 1000),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            tr('音调修正'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          subtitle: Text(
            tr('变速时保持原始音调（关闭则变速同时变调）'),
            style: TextStyle(color: p.textSecondary, fontSize: 11),
          ),
          value: s.pitchCorrection,
          onChanged: controller.setPitchCorrection,
        ),
        const SizedBox(height: 6),
        _GroupTitle(tr('均衡器（EQ 预设）')),
        StormSelectField<String>(
          value: kEqPresets.any((e) => e.id == s.eqPreset) ? s.eqPreset : 'off',
          items: [
            for (final preset in kEqPresets)
              DropdownMenuItem(
                value: preset.id,
                child: Text(
                  tr(preset.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null && v != s.eqPreset) controller.setEqPreset(v);
          },
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            tr('响度归一化（loudnorm）'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          subtitle: Text(
            tr('统一不同片源音量，避免切换时忽大忽小'),
            style: TextStyle(color: p.textSecondary, fontSize: 11),
          ),
          value: s.loudNorm,
          onChanged: controller.setLoudNorm,
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            tr('声道下混为立体声'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          subtitle: Text(
            tr('5.1 / 7.1 片源在没有多声道设备时下混为 2 声道'),
            style: TextStyle(color: p.textSecondary, fontSize: 11),
          ),
          value: s.downmixStereo,
          onChanged: controller.setDownmixStereo,
        ),
        const SizedBox(height: 8),
        Text(
          tr('提示：均衡器与响度归一化通过 libmpv 的 af 滤镜链实现；音频延迟为正数表示声音延后。'),
          style: TextStyle(color: p.textSecondary, fontSize: 11, height: 1.5),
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
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
      children: [
        _SheetSlider(
          label: tr('字号'),
          value: s.subtitleFontSize.clamp(12, 48).toDouble(),
          min: 12,
          max: 48,
          valueText: '${s.subtitleFontSize.round()}',
          onChanged: controller.setSubtitleFontSize,
        ),
        _SheetSlider(
          label: tr('距底部'),
          value: s.subtitleBottom.clamp(0, 300).toDouble(),
          min: 0,
          max: 300,
          valueText: '${s.subtitleBottom.round()}',
          onChanged: controller.setSubtitleBottom,
        ),
        _SheetSlider(
          label: tr('延迟'),
          value: (s.subtitleDelayMs / 1000).clamp(-30, 30).toDouble(),
          min: -30,
          max: 30,
          valueText: '${(s.subtitleDelayMs / 1000).toStringAsFixed(1)}s',
          onChanged: (v) => controller.setSubtitleDelayMs(v * 1000),
        ),
        const SizedBox(height: 4),
        _GroupTitle(tr('字幕样式')),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            tr('粗体字幕'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          value: s.subtitleBold,
          onChanged: controller.setSubtitleBold,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              Text(
                tr('字幕颜色'),
                style: TextStyle(color: p.textPrimary, fontSize: 13),
              ),
              const SizedBox(width: 6),
              for (final hex in _subtitleColors)
                Semantics(
                  button: true,
                  selected: s.subtitleColor == hex,
                  label: '#$hex',
                  child: InkResponse(
                    radius: 20,
                    onTap: () => controller.setSubtitleColor(hex),
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: Center(
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Color(int.parse('FF$hex', radix: 16)),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color:
                                  s.subtitleColor == hex ? p.accent : p.divider,
                              width: s.subtitleColor == hex ? 2.5 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _GroupTitle(tr('字幕编码')),
        StormSelectField<String>(
          value: kSubtitleEncodings.contains(s.subtitleEncoding)
              ? s.subtitleEncoding
              : 'auto',
          items: [
            for (final enc in kSubtitleEncodingOptions)
              DropdownMenuItem(
                value: enc.$1,
                child: Text(
                  tr(enc.$2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null && v != s.subtitleEncoding) {
              controller.setSubtitleEncoding(v);
            }
          },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(
            tr('双语双字幕（第二字幕叠加）'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          subtitle: Text(
            tr('主字幕 + 第二字幕同时显示（secondary-sid）'),
            style: TextStyle(color: p.textSecondary, fontSize: 11),
          ),
          value: s.secondarySubtitle,
          onChanged: controller.setSecondarySubtitle,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(Icons.folder_open_rounded, color: p.accent),
          title: Text(
            tr('加载外挂字幕…'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () =>
              Navigator.of(context).pop(DisplaySheetResult.pickSubtitle),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(Icons.subtitles_rounded, color: p.accent),
          title: Text(
            tr('加载第二字幕（双语）…'),
            style: TextStyle(color: p.textPrimary, fontSize: 13),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context)
              .pop(DisplaySheetResult.pickSecondarySubtitle),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(Icons.subtitles_off_rounded, color: p.accent),
          title: Text(
            tr('关闭字幕'),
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
            onPressed: () => _resetWithUndo(
              context,
              reset: controller.resetSubtitleStyle,
              message: tr('已恢复默认字幕样式'),
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: Text(tr('恢复默认字幕样式')),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr('提示：字幕延迟为正数表示字幕延后出现；支持 SRT / ASS / SSA / VTT / SMI 等格式。'),
          style: TextStyle(color: p.textSecondary, fontSize: 11, height: 1.5),
        ),
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          color: p.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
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
          width: 64,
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
