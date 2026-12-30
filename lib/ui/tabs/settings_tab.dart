// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/file_export.dart';
import '../../core/format.dart';
import '../../core/legal.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../core/theme.dart';
import '../design.dart';
import '../widgets/active_listenable_builder.dart';
import '../widgets/busy_guard.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/lstorm_logo.dart';
import '../widgets/storm_select.dart';
import '../../core/l10n/l10n.dart';

/// 设置页（P3 皮肤 / P1 字幕与续播 / P4 画质增强）。
class SettingsTab extends StatefulWidget {
  const SettingsTab({
    super.key,
    required this.controller,
    this.active = true,
  });

  final PlayerController controller;

  /// 当前是否为可见页签；隐藏时暂停响应控制器通知，避免无意义重建。
  final bool active;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> with BusyGuard {
  PlayerController get controller => widget.controller;

  /// 重置类操作：执行后给出带「撤销」的提示，撤销即恢复操作前的设置。
  void _resetWithUndo(
    BuildContext context, {
    required AppSettings before,
    required VoidCallback reset,
    required String message,
  }) {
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
    return ActiveListenableBuilder(
      listenable: controller,
      active: widget.active,
      builder: (context) {
        final s = controller.settings;
        final narrow = MediaQuery.sizeOf(context).width < 520;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListView(
              padding: narrow ? StormSpacing.pageNarrow : StormSpacing.page,
              children: [
                Text(
                  tr('设置'),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                _SectionCard(
                  title: tr('播放'),
                  icon: Icons.play_circle_outline_rounded,
                  children: [
                    _SwitchRow(
                      title: tr('续播记忆'),
                      subtitle: tr('再次打开同一媒体时，自动回到上次看到的位置'),
                      value: s.resumePlayback,
                      onChanged: (v) => controller
                          .updateSettings(s.copyWith(resumePlayback: v)),
                    ),
                    _SwitchRow(
                      title: tr('自动加载同名字幕'),
                      subtitle: tr('播放时自动匹配同目录下的同名 SRT / ASS / 双语字幕'),
                      value: s.autoSubtitle,
                      onChanged: (v) => controller
                          .updateSettings(s.copyWith(autoSubtitle: v)),
                    ),
                    ListTile(
                      dense: true,
                      leading:
                          Icon(Icons.delete_outline_rounded, color: p.accent),
                      title: Text(tr('清除全部续播记录')),
                      trailing: TextButton(
                        onPressed: isBusy('clearResume')
                            ? null
                            : () => runGuarded('clearResume', () async {
                                  final ok = await showConfirmDialog(
                                    context,
                                    title: tr('清除全部续播记录'),
                                    message: tr('确定要清除全部续播记录吗？'),
                                    confirmLabel: tr('清除'),
                                  );
                                  if (!ok) return;
                                  await controller.clearResumeHistory();
                                  if (!context.mounted) return;
                                  _toast(context, tr('续播记录已清除'));
                                }),
                        child: Text(tr('清除')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: tr('播放与解码'),
                  icon: Icons.memory_rounded,
                  children: [
                    _SwitchRow(
                      title: tr('播放时保持屏幕常亮'),
                      subtitle: tr('仅在播放中保持亮屏，暂停后自动恢复系统息屏策略'),
                      value: s.keepScreenOn,
                      onChanged: (v) => controller
                          .updateSettings(s.copyWith(keepScreenOn: v)),
                    ),
                    _SwitchRow(
                      title: tr('解码失败自动跳过'),
                      subtitle: tr('遇到损坏或无法解码的文件时提示并自动跳到下一项'),
                      value: s.autoSkipOnError,
                      onChanged: (v) => controller
                          .updateSettings(s.copyWith(autoSkipOnError: v)),
                    ),
                    _SwitchRow(
                      title: tr('变速时保持音调'),
                      subtitle: tr('关闭后倍速播放时音调会随速度升高（磁带效果）'),
                      value: s.pitchCorrection,
                      onChanged: controller.setPitchCorrection,
                    ),
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.tune_rounded, color: p.accent),
                      title: Text(tr('导入 mpv.conf 配置')),
                      subtitle: Text(
                        tr('仅导入字幕 / 画质 / 音频等安全项；vo、hwdec、网络相关项会被忽略'),
                      ),
                      onTap: isBusy('importMpv')
                          ? null
                          : () => runGuarded(
                              'importMpv', () => _importMpvConf(context)),
                    ),
                    _SelectRow<String>(
                      label: tr('硬件解码策略'),
                      icon: Icons.memory_rounded,
                      value: kHardwareDecodeModes.contains(s.hardwareDecode)
                          ? s.hardwareDecode
                          : 'auto-safe',
                      items: [
                        for (final mode in [
                          ('auto-safe', tr('自动（推荐）')),
                          ('auto', tr('强制硬解')),
                          ('no', tr('仅软解')),
                        ])
                          DropdownMenuItem(
                            value: mode.$1,
                            child: Text(
                              mode.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null && v != s.hardwareDecode) {
                          controller
                              .updateSettings(s.copyWith(hardwareDecode: v));
                        }
                      },
                    ),
                    _SelectRow<String>(
                      label: tr('语言 / Language'),
                      icon: Icons.translate_rounded,
                      value: kLanguageNativeNames.containsKey(s.language)
                          ? s.language
                          : 'zh',
                      items: [
                        for (final entry in kLanguageNativeNames.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(
                              entry.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null && v != s.language) {
                          controller.setLanguage(v);
                        }
                      },
                    ),
                    _SelectRow<String>(
                      label: tr('首选音轨'),
                      icon: Icons.audiotrack_rounded,
                      value: const {'zh', 'en', 'ja', ''}
                              .contains(s.preferredAudioLang)
                          ? s.preferredAudioLang
                          : 'zh',
                      items: [
                        for (final opt in const [
                          ('zh', '中文音轨'),
                          ('en', '英语音轨'),
                          ('ja', '日语音轨'),
                          ('', '不指定'),
                        ])
                          DropdownMenuItem(
                            value: opt.$1,
                            child: Text(
                              tr(opt.$2),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null && v != s.preferredAudioLang) {
                          controller.updateSettings(
                            s.copyWith(preferredAudioLang: v),
                          );
                        }
                      },
                    ),
                    _SelectRow<String>(
                      label: tr('首选字幕'),
                      icon: Icons.subtitles_rounded,
                      value: const {'zh', 'en', 'ja', ''}
                              .contains(s.preferredSubtitleLang)
                          ? s.preferredSubtitleLang
                          : 'zh',
                      items: [
                        for (final opt in const [
                          ('zh', '中文字幕'),
                          ('en', '英文字幕'),
                          ('ja', '日文字幕'),
                          ('', '不指定'),
                        ])
                          DropdownMenuItem(
                            value: opt.$1,
                            child: Text(
                              tr(opt.$2),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null && v != s.preferredSubtitleLang) {
                          controller.updateSettings(
                            s.copyWith(preferredSubtitleLang: v),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
                const SizedBox(height: 18),
                _GroupLabel(tr('音频与画质')),
                _SectionCard(
                  title: tr('音频处理'),
                  icon: Icons.graphic_eq_rounded,
                  children: [
                    _SelectRow<String>(
                      label: tr('均衡器（EQ 预设）'),
                      icon: Icons.graphic_eq_rounded,
                      value: kEqPresets.any((e) => e.id == s.eqPreset)
                          ? s.eqPreset
                          : 'off',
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
                        if (v != null && v != s.eqPreset) {
                          controller.setEqPreset(v);
                        }
                      },
                    ),
                    _SwitchRow(
                      title: tr('响度归一化'),
                      subtitle: tr('统一不同片源音量（loudnorm，I=-16 LUFS）'),
                      value: s.loudNorm,
                      onChanged: controller.setLoudNorm,
                    ),
                    _SwitchRow(
                      title: tr('多声道下混为立体声'),
                      subtitle: tr('5.1 / 7.1 片源在没有多声道设备时下混为 2 声道'),
                      value: s.downmixStereo,
                      onChanged: controller.setDownmixStereo,
                    ),
                    _SliderRow(
                      label: tr('音频延迟'),
                      valueText: trArgs('{0} 秒',
                          [(s.audioDelayMs / 1000).toStringAsFixed(2)]),
                      min: -10,
                      max: 10,
                      divisions: 200,
                      value: (s.audioDelayMs / 1000).clamp(-10, 10).toDouble(),
                      onChanged: (v) => controller.setAudioDelayMs(v * 1000),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: tr('画质与 HDR'),
                  icon: Icons.hdr_on_rounded,
                  children: [
                    _SelectRow<String>(
                      label: tr('色调映射'),
                      icon: Icons.hdr_on_rounded,
                      value: kToneMappingModes.contains(s.toneMapping)
                          ? s.toneMapping
                          : 'off',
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
                    _SelectRow<String>(
                      label: tr('着色器预设（GLSL）'),
                      icon: Icons.auto_fix_high_rounded,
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
                    _SwitchRow(
                      title: tr('帧同步 / 运动补帧'),
                      subtitle: tr('display-resample + interpolation，减少运动画面抖动'),
                      value: s.frameSync,
                      onChanged: controller.setFrameSync,
                    ),
                    _SelectRow<String>(
                      label: tr('画面比例'),
                      icon: Icons.aspect_ratio_rounded,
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
                    const SizedBox(height: 6),
                  ],
                ),
                const SizedBox(height: 18),
                _GroupLabel(tr('字幕')),
                _SectionCard(
                  title: tr('字幕'),
                  icon: Icons.subtitles_rounded,
                  children: [
                    _SliderRow(
                      label: tr('字幕字号'),
                      valueText: '${s.subtitleFontSize.round()}',
                      min: 12,
                      max: 48,
                      divisions: 36,
                      value: s.subtitleFontSize.clamp(12, 48).toDouble(),
                      onChanged: controller.setSubtitleFontSize,
                    ),
                    _SliderRow(
                      label: tr('字幕位置（距底部）'),
                      valueText: '${s.subtitleBottom.round()}',
                      min: 0,
                      max: 300,
                      divisions: 60,
                      value: s.subtitleBottom.clamp(0, 300).toDouble(),
                      onChanged: controller.setSubtitleBottom,
                    ),
                    _SliderRow(
                      label: tr('字幕延迟'),
                      valueText: trArgs('{0} 秒',
                          [(s.subtitleDelayMs / 1000).toStringAsFixed(1)]),
                      min: -30,
                      max: 30,
                      divisions: 300,
                      value:
                          (s.subtitleDelayMs / 1000).clamp(-30, 30).toDouble(),
                      onChanged: (v) => controller.setSubtitleDelayMs(v * 1000),
                    ),
                    _SelectRow<String>(
                      label: tr('字幕编码'),
                      icon: Icons.translate_rounded,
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
                    _SwitchRow(
                      title: tr('双语双字幕叠加'),
                      subtitle: tr('主字幕 + 第二字幕同时显示（可在播放页加载第二字幕）'),
                      value: s.secondarySubtitle,
                      onChanged: controller.setSecondarySubtitle,
                    ),
                    _SwitchRow(
                      title: tr('粗体字幕'),
                      subtitle: tr('内封 / 外挂文本字幕使用粗体显示'),
                      value: s.subtitleBold,
                      onChanged: controller.setSubtitleBold,
                    ),
                    _SliderRow(
                      label: tr('字幕描边'),
                      valueText: s.subtitleBorder.toStringAsFixed(1),
                      min: 0,
                      max: 8,
                      divisions: 16,
                      value: s.subtitleBorder.clamp(0, 8).toDouble(),
                      onChanged: controller.setSubtitleBorder,
                    ),
                    _TextFieldRow(
                      label: tr('字幕字体'),
                      value: s.subtitleFontFamily,
                      hint: tr('留空跟随系统默认'),
                      onCommit: controller.setSubtitleFontFamily,
                    ),
                    _SwitchRow(
                      title: tr('保留内嵌 ASS 样式'),
                      subtitle: tr('关闭时用上面的字幕设置覆盖片源内嵌样式'),
                      value: s.keepAssStyle,
                      onChanged: controller.setKeepAssStyle,
                    ),
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => _resetWithUndo(
                            context,
                            before: s,
                            reset: controller.resetSubtitleStyle,
                            message: tr('已恢复默认字幕样式'),
                          ),
                          icon: const Icon(Icons.restart_alt_rounded, size: 18),
                          label: Text(tr('恢复默认字幕样式')),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: tr('画质增强'),
                  icon: Icons.auto_awesome_rounded,
                  children: [
                    _SelectRow<String>(
                      label: tr('画质预设'),
                      icon: Icons.auto_awesome_rounded,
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
                    const SizedBox(height: 2),
                    _SliderRow(
                      label: tr('亮度'),
                      valueText: s.brightness.round().toString(),
                      min: -50,
                      max: 50,
                      divisions: 100,
                      value: s.brightness.clamp(-50, 50).toDouble(),
                      onChanged: (v) => controller.updateSettings(
                          s.copyWith(brightness: v.roundToDouble())),
                    ),
                    _SliderRow(
                      label: tr('对比度'),
                      valueText: s.contrast.round().toString(),
                      min: -50,
                      max: 50,
                      divisions: 100,
                      value: s.contrast.clamp(-50, 50).toDouble(),
                      onChanged: (v) => controller.updateSettings(
                          s.copyWith(contrast: v.roundToDouble())),
                    ),
                    _SliderRow(
                      label: tr('饱和度'),
                      valueText: s.saturation.round().toString(),
                      min: -50,
                      max: 50,
                      divisions: 100,
                      value: s.saturation.clamp(-50, 50).toDouble(),
                      onChanged: (v) => controller.updateSettings(
                          s.copyWith(saturation: v.roundToDouble())),
                    ),
                    _SliderRow(
                      label: tr('伽马'),
                      valueText: s.gamma.round().toString(),
                      min: -50,
                      max: 50,
                      divisions: 100,
                      value: s.gamma.clamp(-50, 50).toDouble(),
                      onChanged: (v) => controller
                          .updateSettings(s.copyWith(gamma: v.roundToDouble())),
                    ),
                    _SliderRow(
                      label: tr('色相'),
                      valueText: s.hue.round().toString(),
                      min: -50,
                      max: 50,
                      divisions: 100,
                      value: s.hue.clamp(-50, 50).toDouble(),
                      onChanged: (v) => controller
                          .updateSettings(s.copyWith(hue: v.roundToDouble())),
                    ),
                    _SliderRow(
                      label: tr('锐化'),
                      valueText: s.sharpen.toStringAsFixed(2),
                      min: 0,
                      max: 1,
                      divisions: 20,
                      value: s.sharpen.clamp(0, 1).toDouble(),
                      onChanged: (v) => controller.updateSettings(
                          s.copyWith(sharpen: (v * 100).round() / 100)),
                    ),
                    _SwitchRow(
                      title: tr('反交错'),
                      subtitle: tr('改善隔行扫描的老旧 DVD / TS 片源'),
                      value: s.deinterlace,
                      onChanged: (v) =>
                          controller.updateSettings(s.copyWith(deinterlace: v)),
                    ),
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 10),
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final hint = Text(
                            tr('参数实时作用于 libmpv 渲染管线，播放中立即生效'),
                            style:
                                TextStyle(color: p.textSecondary, fontSize: 12),
                          );
                          final reset = TextButton.icon(
                            onPressed: () => _resetWithUndo(
                              context,
                              before: s,
                              reset: controller.resetVideoEnhancement,
                              message: tr('已复位画质增强参数'),
                            ),
                            icon:
                                const Icon(Icons.restart_alt_rounded, size: 18),
                            label: Text(tr('复位')),
                          );
                          if (box.maxWidth < 520) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                hint,
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: reset,
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: hint),
                              reset,
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _GroupLabel(tr('外观与语言')),
                _SectionCard(
                  title: tr('外观皮肤'),
                  icon: Icons.palette_outlined,
                  children: [
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 6),
                      child: Builder(
                        builder: (context) {
                          final skins = <StormPalette>[
                            ...StormPalette.all,
                            if (StormPalette.isCustomId(s.skinId) &&
                                StormPalette.fromSettings(s).label.isNotEmpty)
                              StormPalette.fromSettings(s),
                          ];
                          final current = skins.firstWhere(
                            (e) => e.id == s.skinId,
                            orElse: () => StormPalette.byId(s.skinId),
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SkinSelect(
                                value: current.id,
                                skins: skins,
                                onChanged: (id) {
                                  if (id != null && id != s.skinId) {
                                    controller.setSkin(id);
                                  }
                                },
                              ),
                              const SizedBox(height: 8),
                              Text(
                                tr(current.description),
                                style: TextStyle(
                                    color: p.textSecondary, fontSize: 12),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: isBusy('exportTheme')
                                ? null
                                : () => runGuarded(
                                    'exportTheme', () => _exportTheme(context)),
                            icon: const Icon(Icons.ios_share_rounded, size: 17),
                            label: Text(tr('导出当前主题 JSON')),
                          ),
                          OutlinedButton.icon(
                            onPressed: isBusy('importTheme')
                                ? null
                                : () => runGuarded(
                                    'importTheme', () => _importTheme(context)),
                            icon: const Icon(Icons.file_open_rounded, size: 17),
                            label: Text(tr('导入主题 JSON')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _GroupLabel(tr('数据与关于')),
                _SectionCard(
                  title: tr('数据与诊断'),
                  icon: Icons.assessment_outlined,
                  children: [
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 6),
                      child: Text(
                        trArgs('已记录 {0} 个媒体的播放统计 · 累计播放 {1} 次 · 累计观看 {2}', [
                          controller.totalStatCount,
                          controller.totalPlayCount,
                          formatDuration(Duration(
                              milliseconds: controller.totalWatchedMs)),
                        ]),
                        style: TextStyle(color: p.textSecondary, fontSize: 12),
                      ),
                    ),
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: isBusy('exportDiag')
                                ? null
                                : () => runGuarded('exportDiag',
                                    () => _exportDiagnostics(context)),
                            icon:
                                const Icon(Icons.bug_report_outlined, size: 17),
                            label: Text(tr('导出诊断信息（本地）')),
                          ),
                          OutlinedButton.icon(
                            onPressed: isBusy('clearStats')
                                ? null
                                : () => runGuarded('clearStats', () async {
                                      final ok = await showConfirmDialog(
                                        context,
                                        title: tr('清空播放统计'),
                                        message: tr('确定要清空全部播放统计吗？'),
                                        confirmLabel: tr('清空'),
                                      );
                                      if (!ok) return;
                                      await controller.clearStats();
                                      if (!context.mounted) return;
                                      _toast(context, tr('播放统计已清空'));
                                    }),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 17),
                            label: Text(tr('清空播放统计')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: tr('关于'),
                  icon: Icons.info_outline_rounded,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const LstormLogo(size: 44),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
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
                                      '${tr(kAppTagline)} · Flutter + libmpv',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '${tr('一套 Dart 代码覆盖 Android 与桌面端（Windows / macOS / Linux）。')}\n'
                            '${tr('本软件为独立开发的开源项目，界面、LOGO 与代码均为原创。')}',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13,
                              height: 1.6,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _InfoRow(
                            icon: Icons.alternate_email_rounded,
                            label: tr('联系邮箱'),
                            value: kAppEmail,
                            onTap: () => _copy(context, kAppEmail),
                          ),
                          const SizedBox(height: 6),
                          _InfoRow(
                            icon: Icons.open_in_new_rounded,
                            label: tr('项目发布页'),
                            value: kAppReleasesUrl,
                            onTap: () => _copy(context, kAppReleasesUrl),
                          ),
                          const SizedBox(height: 6),
                          _InfoRow(
                            icon: Icons.source_rounded,
                            label: tr('开源仓库'),
                            value: kAppRepoUrl,
                            onTap: () => _copy(context, kAppRepoUrl),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => _showDisclaimer(context),
                            icon: const Icon(Icons.gavel_rounded, size: 18),
                            label: Text(tr('查看完整免责声明')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) _toast(context, tr('已复制到剪贴板'));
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
      // 结果摘要由控制器通过 notices 统一提示（外壳/播放页监听），此处不再重复弹出。
      await controller.applyMpvConf(text);
    } catch (e) {
      if (context.mounted) _toast(context, trArgs('mpv.conf 导入失败：{0}', [e]));
    }
  }

  Future<void> _exportTheme(BuildContext context) async {
    try {
      final palette = StormPalette.fromSettings(controller.settings);
      final json = controller.exportCurrentThemeJson(palette);
      final safeId = palette.id.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final path = await saveTextFile(
        dialogTitle: tr('导出主题'),
        fileName: 'lstormplayer-theme-$safeId.json',
        text: json,
      );
      if (!context.mounted) return;
      if (path != null) _toast(context, trArgs('主题已导出：{0}', [path]));
    } catch (e) {
      if (context.mounted) _toast(context, trArgs('主题导出失败：{0}', [e]));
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
      _toast(context, ok ? tr('自定义主题已应用') : tr('主题文件格式不正确'));
    } catch (e) {
      if (context.mounted) _toast(context, trArgs('主题导入失败：{0}', [e]));
    }
  }

  Future<void> _exportDiagnostics(BuildContext context) async {
    try {
      final text = controller.diagnosticsText(kAppVersion);
      final path = await saveTextFile(
        dialogTitle: tr('导出诊断信息'),
        fileName: 'lstormplayer-diagnostics.txt',
        text: text,
      );
      if (!context.mounted) return;
      if (path != null) _toast(context, trArgs('诊断信息已导出：{0}', [path]));
    } catch (e) {
      if (context.mounted) _toast(context, trArgs('诊断信息导出失败：{0}', [e]));
    }
  }

  void _showDisclaimer(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('免责声明')),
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
            child: Text(tr('我已阅读')),
          ),
        ],
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 4, 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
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
        borderRadius: BorderRadius.circular(StormRadius.lg),
        border: Border.all(color: p.divider),
        boxShadow: p.isDark
            ? null
            : [
                BoxShadow(
                  color: p.cardShadow,
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 13, 16, 11),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.divider),
            ...children,
          ],
        ),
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
    final labelWidget = Text(
      label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: p.textPrimary, fontSize: 13),
    );
    final valueWidget = Text(
      valueText,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.right,
      style: TextStyle(color: p.textSecondary, fontSize: 12),
    );
    final slider = Slider(
      min: min,
      max: max,
      divisions: divisions,
      value: safe,
      onChanged: onChanged,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 12, 0),
      child: LayoutBuilder(
        builder: (context, c) {
          // 窄屏（手机）：标题与数值占一行，滑杆独占下一行，避免标签被挤压或滑杆过短。
          if (c.maxWidth < 380) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: labelWidget),
                    const SizedBox(width: 8),
                    Flexible(child: valueWidget),
                  ],
                ),
                slider,
              ],
            );
          }
          return Row(
            children: [
              SizedBox(width: 128, child: labelWidget),
              Expanded(child: slider),
              SizedBox(width: 64, child: valueWidget),
            ],
          );
        },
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
    final labelWidget = Text(
      widget.label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: p.textPrimary, fontSize: 13),
    );
    final input = SizedBox(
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
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 2),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 380) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [labelWidget, const SizedBox(height: 6), input],
            );
          }
          return Row(
            children: [
              SizedBox(width: 128, child: labelWidget),
              Expanded(child: input),
            ],
          );
        },
      ),
    );
  }
}

/// 皮肤下拉选择器：展开项展示配色预览色点 + 名称 + 描述，收起态展示当前皮肤。
class _SkinSelect extends StatelessWidget {
  const _SkinSelect({
    required this.value,
    required this.skins,
    required this.onChanged,
  });

  final String value;
  final List<StormPalette> skins;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final safeValue = skins.any((e) => e.id == value) ? value : skins.first.id;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: p.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.divider),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeValue,
          isExpanded: true,
          isDense: true,
          itemHeight: 58,
          borderRadius: BorderRadius.circular(12),
          dropdownColor: p.surface,
          icon: Icon(Icons.expand_more_rounded, color: p.textSecondary),
          selectedItemBuilder: (context) => [
            for (final skin in skins)
              Align(
                alignment: Alignment.centerLeft,
                child: _SkinOptionRow(palette: skin, compact: true),
              ),
          ],
          items: [
            for (final skin in skins)
              DropdownMenuItem<String>(
                value: skin.id,
                child: _SkinOptionRow(palette: skin),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _SkinOptionRow extends StatelessWidget {
  const _SkinOptionRow({required this.palette, this.compact = false});

  final StormPalette palette;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cur = StormPalette.of(context);
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: palette.brandGradient),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(palette.label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: cur.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!compact)
                Text(
                  tr(palette.description),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cur.textSecondary, fontSize: 11.5),
                ),
            ],
          ),
        ),
        if (compact)
          for (final color in [
            palette.background,
            palette.surface,
            palette.accent,
            palette.accentAlt,
          ])
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4),
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: cur.divider),
                ),
              ),
            ),
      ],
    );
  }
}

/// 设置页统一选择行：宽屏左标签右下拉，窄屏上下排列，节省纵向空间。
class _SelectRow<T> extends StatelessWidget {
  const _SelectRow({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    final labelWidget = Text(
      label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: p.textPrimary, fontSize: 13),
    );
    final field = StormSelectField<T>(
      value: value,
      items: items,
      onChanged: onChanged,
      icon: icon,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 280) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [labelWidget, const SizedBox(height: 6), field],
            );
          }
          return Row(
            children: [
              SizedBox(width: 128, child: labelWidget),
              Expanded(child: field),
            ],
          );
        },
      ),
    );
  }
}

/// 「关于」页信息行：展示邮箱 / 链接等，点击复制到剪贴板。
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = StormPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 18, color: p.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(color: p.textSecondary, fontSize: 11),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.copy_rounded, size: 15, color: p.textSecondary),
          ],
        ),
      ),
    );
  }
}
