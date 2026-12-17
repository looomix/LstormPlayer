// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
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
              title: '播放与解码',
              icon: Icons.memory_rounded,
              children: [
                _SwitchRow(
                  title: '播放时保持屏幕常亮',
                  subtitle: '仅在播放中保持亮屏，暂停后自动恢复系统息屏策略',
                  value: s.keepScreenOn,
                  onChanged: (v) =>
                      controller.updateSettings(s.copyWith(keepScreenOn: v)),
                ),
                _SwitchRow(
                  title: '解码失败自动跳过',
                  subtitle: '遇到损坏或无法解码的文件时提示并自动跳到下一项',
                  value: s.autoSkipOnError,
                  onChanged: (v) =>
                      controller.updateSettings(s.copyWith(autoSkipOnError: v)),
                ),
                _SwitchRow(
                  title: '变速时保持音调',
                  subtitle: '关闭后倍速播放时音调会随速度升高（磁带效果）',
                  value: s.pitchCorrection,
                  onChanged: controller.setPitchCorrection,
                ),
                ListTile(
                  dense: true,
                  leading: Icon(Icons.tune_rounded, color: p.accent),
                  title: const Text('导入 mpv.conf 配置'),
                  subtitle: const Text(
                    '仅导入字幕 / 画质 / 音频等安全项；vo、hwdec、网络相关项会被忽略',
                  ),
                  onTap: () => _importMpvConf(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '硬件解码策略',
                        style: TextStyle(color: p.textPrimary, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final mode in const [
                            ('auto-safe', '自动（推荐）'),
                            ('auto', '强制硬解'),
                            ('no', '仅软解'),
                          ])
                            ChoiceChip(
                              label: Text(mode.$2),
                              selected: s.hardwareDecode == mode.$1,
                              onSelected: (_) => controller.updateSettings(
                                s.copyWith(hardwareDecode: mode.$1),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '语言 / Language',
                          style: TextStyle(color: p.textPrimary, fontSize: 13),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('简体中文'),
                        selected: s.language == 'zh',
                        onSelected: (_) => controller.setLanguage('zh'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('English'),
                        selected: s.language == 'en',
                        onSelected: (_) => controller.setLanguage('en'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '首选音轨 / 字幕语言',
                          style: TextStyle(color: p.textPrimary, fontSize: 13),
                        ),
                      ),
                      DropdownButton<String>(
                        value: s.preferredAudioLang,
                        items: const [
                          DropdownMenuItem(value: 'zh', child: Text('中文音轨')),
                          DropdownMenuItem(value: 'en', child: Text('英语音轨')),
                          DropdownMenuItem(value: 'ja', child: Text('日语音轨')),
                          DropdownMenuItem(value: '', child: Text('不指定')),
                        ],
                        onChanged: (v) => controller.updateSettings(
                          s.copyWith(preferredAudioLang: v ?? 'zh'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      DropdownButton<String>(
                        value: kLanguages.contains(s.preferredSubtitleLang) ||
                                const {'ja', 'ko', ''}
                                    .contains(s.preferredSubtitleLang)
                            ? s.preferredSubtitleLang
                            : 'zh',
                        items: const [
                          DropdownMenuItem(value: 'zh', child: Text('中文字幕')),
                          DropdownMenuItem(value: 'en', child: Text('英文字幕')),
                          DropdownMenuItem(value: 'ja', child: Text('日文字幕')),
                          DropdownMenuItem(value: '', child: Text('不指定')),
                        ],
                        onChanged: (v) => controller.updateSettings(
                          s.copyWith(preferredSubtitleLang: v ?? 'zh'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: '音频处理',
              icon: Icons.graphic_eq_rounded,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in kEqPresets)
                        ChoiceChip(
                          label: Text(preset.label),
                          selected: s.eqPreset == preset.id,
                          onSelected: (_) => controller.setEqPreset(preset.id),
                        ),
                    ],
                  ),
                ),
                _SwitchRow(
                  title: '响度归一化',
                  subtitle: '统一不同片源音量（loudnorm，I=-16 LUFS）',
                  value: s.loudNorm,
                  onChanged: controller.setLoudNorm,
                ),
                _SwitchRow(
                  title: '多声道下混为立体声',
                  subtitle: '5.1 / 7.1 片源在没有多声道设备时下混为 2 声道',
                  value: s.downmixStereo,
                  onChanged: controller.setDownmixStereo,
                ),
                _SliderRow(
                  label: '音频延迟',
                  valueText: '${(s.audioDelayMs / 1000).toStringAsFixed(2)} 秒',
                  min: -5,
                  max: 5,
                  divisions: 200,
                  value: (s.audioDelayMs / 1000).clamp(-5, 5).toDouble(),
                  onChanged: (v) => controller.setAudioDelayMs(v * 1000),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: '画质与 HDR',
              icon: Icons.hdr_on_rounded,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in const [
                        ('off', '色调映射：关'),
                        ('auto', '自动'),
                        ('spline', 'Spline'),
                        ('bt.2390', 'BT.2390'),
                        ('reinhard', 'Reinhard'),
                        ('clip', 'Clip'),
                      ])
                        ChoiceChip(
                          label: Text(mode.$2),
                          selected: s.toneMapping == mode.$1,
                          onSelected: (_) => controller.setToneMapping(mode.$1),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in kShaderPresets)
                        ChoiceChip(
                          label: Text('着色器：${preset.label}'),
                          selected: s.shaderPreset == preset.id,
                          onSelected: (_) => controller.setShaderPreset(preset.id),
                        ),
                    ],
                  ),
                ),
                _SwitchRow(
                  title: '帧同步 / 运动补帧',
                  subtitle: 'display-resample + interpolation，减少运动画面抖动',
                  value: s.frameSync,
                  onChanged: controller.setFrameSync,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final mode in kAspectModes)
                        ChoiceChip(
                          label: Text('比例：${mode.label}'),
                          selected: s.aspectMode == mode.id,
                          onSelected: (_) => controller.setAspectMode(mode.id),
                        ),
                    ],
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
                _SliderRow(
                  label: '字幕编码',
                  valueText: s.subtitleEncoding,
                  min: 0,
                  max: 4,
                  divisions: 4,
                  value: const ['auto', 'utf-8', 'gb18030', 'big5', 'shift_jis']
                      .indexOf(s.subtitleEncoding)
                      .clamp(0, 4)
                      .toDouble(),
                  onChanged: (v) {
                    const list = [
                      'auto', 'utf-8', 'gb18030', 'big5', 'shift_jis',
                    ];
                    controller
                        .setSubtitleEncoding(list[v.round().clamp(0, 4)]);
                  },
                ),
                _SwitchRow(
                  title: '双语双字幕叠加',
                  subtitle: '主字幕 + 第二字幕同时显示（可在播放页加载第二字幕）',
                  value: s.secondarySubtitle,
                  onChanged: controller.setSecondarySubtitle,
                ),
                _SwitchRow(
                  title: '粗体字幕',
                  subtitle: '内封 / 外挂文本字幕使用粗体显示',
                  value: s.subtitleBold,
                  onChanged: controller.setSubtitleBold,
                ),
                _SliderRow(
                  label: '字幕描边',
                  valueText: s.subtitleBorder.toStringAsFixed(1),
                  min: 0,
                  max: 8,
                  divisions: 16,
                  value: s.subtitleBorder.clamp(0, 8).toDouble(),
                  onChanged: controller.setSubtitleBorder,
                ),
                _TextFieldRow(
                  label: '字幕字体',
                  value: s.subtitleFontFamily,
                  hint: '留空跟随系统默认',
                  onCommit: controller.setSubtitleFontFamily,
                ),
                _SwitchRow(
                  title: '保留内嵌 ASS 样式',
                  subtitle: '关闭时用上面的字幕设置覆盖片源内嵌样式',
                  value: s.keepAssStyle,
                  onChanged: controller.setKeepAssStyle,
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
                  label: '色相',
                  valueText: s.hue.round().toString(),
                  min: -50,
                  max: 50,
                  divisions: 100,
                  value: s.hue.clamp(-50, 50).toDouble(),
                  onChanged: (v) => controller
                      .updateSettings(s.copyWith(hue: v.roundToDouble())),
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
                      if (StormPalette.isCustomId(s.skinId) &&
                          StormPalette.fromSettings(s).label != '')
                        _SkinCard(
                          palette: StormPalette.fromSettings(s),
                          selected: true,
                          onTap: () {},
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _exportTheme(context),
                        icon: const Icon(Icons.ios_share_rounded, size: 17),
                        label: const Text('导出当前主题 JSON'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _importTheme(context),
                        icon: const Icon(Icons.file_open_rounded, size: 17),
                        label: const Text('导入主题 JSON'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: '数据与诊断',
              icon: Icons.assessment_outlined,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: Text(
                    '已记录 ${controller.totalStatCount} 个媒体的播放统计 · '
                    '累计播放 ${controller.totalPlayCount} 次 · '
                    '累计观看 ${formatDuration(Duration(milliseconds: controller.totalWatchedMs))}',
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _exportDiagnostics(context),
                        icon: const Icon(Icons.bug_report_outlined, size: 17),
                        label: const Text('导出诊断信息（本地）'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await controller.clearStats();
                          if (!context.mounted) return;
                          _toast(context, '播放统计已清空');
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 17),
                        label: const Text('清空播放统计'),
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

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _importMpvConf(BuildContext context) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        type: FileType.custom,
        allowedExtensions: const ['conf', 'txt'],
      );
      if (result == null) return;
      final path = result.files.single.path;
      if (path == null) return;
      final text = await File(path).readAsString();
      final summary = await controller.applyMpvConf(text);
      if (!context.mounted) return;
      _toast(context, summary);
    } catch (e) {
      if (context.mounted) _toast(context, 'mpv.conf 导入失败：$e');
    }
  }

  Future<void> _exportTheme(BuildContext context) async {
    try {
      final palette = StormPalette.fromSettings(controller.settings);
      final json = controller.exportCurrentThemeJson(palette);
      final path = await FilePicker.platform.saveFile(
        dialogTitle: '导出主题',
        fileName: 'stormplayer-theme-${palette.id.replaceAll(':', '_')}.json',
        bytes: utf8.encode(json),
      );
      if (!context.mounted) return;
      if (path != null) _toast(context, '主题已导出：$path');
    } catch (e) {
      if (context.mounted) _toast(context, '主题导出失败：$e');
    }
  }

  Future<void> _importTheme(BuildContext context) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      final path = result?.files.single.path;
      if (path == null) return;
      final text = await File(path).readAsString();
      final ok = await controller.importCustomTheme(text);
      if (!context.mounted) return;
      _toast(context, ok ? '自定义主题已应用' : '主题文件格式不正确');
    } catch (e) {
      if (context.mounted) _toast(context, '主题导入失败：$e');
    }
  }

  Future<void> _exportDiagnostics(BuildContext context) async {
    try {
      final text = controller.diagnosticsText(kAppVersion);
      final path = await FilePicker.platform.saveFile(
        dialogTitle: '导出诊断信息',
        fileName: 'stormplayer-diagnostics.txt',
        bytes: utf8.encode(text),
      );
      if (!context.mounted) return;
      if (path != null) _toast(context, '诊断信息已导出：$path');
    } catch (e) {
      if (context.mounted) _toast(context, '诊断信息导出失败：$e');
    }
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

/// 单行文本设置：编辑框在失去焦点或按回车时提交。
class _TextFieldRow extends StatefulWidget {
  const _TextFieldRow({
    required this.label,
    required this.value,
    required this.hint,
    required this.onCommit,
  });

  final String label;
  final String value;
  final String hint;
  final ValueChanged<String> onCommit;

  @override
  State<_TextFieldRow> createState() => _TextFieldRowState();
}

class _TextFieldRowState extends State<_TextFieldRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(covariant _TextFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 外部值变化（如恢复默认）时同步，但不覆盖用户正在输入的内容。
    if (oldWidget.value != widget.value && _controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    final text = _controller.text.trim();
    if (text != widget.value) widget.onCommit(text);
  }

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: Row(
        children: [
          SizedBox(
            width: 128,
            child: Text(
              widget.label,
              style: TextStyle(color: p.textPrimary, fontSize: 13),
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 38,
              child: TextField(
                controller: _controller,
                onSubmitted: (_) => _commit(),
                onTapOutside: (_) {
                  _commit();
                  FocusScope.of(context).unfocus();
                },
                style: TextStyle(color: p.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  hintStyle: TextStyle(color: p.textSecondary, fontSize: 12),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: p.divider),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: p.accent),
                  ),
                ),
              ),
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