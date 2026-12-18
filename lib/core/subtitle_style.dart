/// 字幕样式到 mpv 属性的映射（纯函数，便于单测）。
///
/// LstormPlayer 的 UI 用更直观的「字号 / 距底部像素」表达字幕样式；
/// mpv 使用 `sub-font-size`（相对 720p 的字号）与 `sub-pos`（0–150，默认 100）。
/// 本模块集中处理两者换算，避免各处散落魔法数字。
library;

/// 「距底部」UI 值 → mpv `sub-pos`。
///
/// - UI 默认 96 对应 mpv 默认 100（保持既有观感）；
/// - 数值越大表示离底部越远，在屏幕上越靠上，因此 sub-pos 越小；
/// - 结果夹在 mpv 合法区间 [0, 150]。
double subtitleBottomToMpvPos(double bottom) {
  const uiDefault = 96.0;
  const mpvDefault = 100.0;
  const unitScale = 0.35;
  final pos = mpvDefault - (bottom - uiDefault) * unitScale;
  return pos.clamp(0.0, 150.0);
}

/// 6 位十六进制颜色（如 `FFFFFF`）→ mpv `sub-color` 值（`#RRGGBB`）。
/// 非法输入回退为白色，保证下发值总是合法。
String subtitleColorToMpv(String hex) {
  final value = hex.trim().replaceFirst('#', '');
  if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) {
    return '#${value.toUpperCase()}';
  }
  return '#FFFFFF';
}

/// 粗体开关 → mpv `sub-bold` 值。
String subtitleBoldToMpv(bool bold) => bold ? 'yes' : 'no';

/// 描边粗细（UI 0–8）→ mpv `sub-border-size`（mpv 默认 3.0）。
/// 夹在 [0, 8] 并保留一位小数，保证下发值稳定且合法。
String subtitleBorderToMpv(double size) =>
    size.clamp(0.0, 8.0).toStringAsFixed(1);

/// ASS 样式保留开关 → mpv `sub-ass-override`。
///
/// - `true`：保留内嵌 ASS 自带样式（LibAss 默认行为，mpv 值为 `no`）；
/// - `false`：用 LstormPlayer 的字幕设置覆盖内嵌样式（mpv 值为 `yes`）。
/// 注意语义方向：这里 UI 说的是「是否保留」，mpv 说的是「是否覆盖」，两者相反。
String subtitleAssOverrideToMpv(bool keepAssStyle) =>
    keepAssStyle ? 'no' : 'yes';

/// 字幕字体族 → mpv `sub-font`。空字符串表示跟随 mpv 默认（sans-serif）。
String subtitleFontToMpv(String family) {
  final trimmed = family.trim();
  return trimmed.isEmpty ? 'sans-serif' : trimmed;
}
