/// 时间 / 倍速格式化工具（纯函数，便于单元测试）。
library;

/// 将 [d] 格式化为 `mm:ss` 或 `h:mm:ss`；负数按 0 处理。
String formatDuration(Duration d) {
  if (d < Duration.zero) d = Duration.zero;
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// 倍速显示：整数位补 `.0`，其余原样（1.25 → `1.25`，1.0 → `1.0`）。
String formatRate(double rate) {
  return rate == rate.roundToDouble()
      ? rate.toStringAsFixed(1)
      : rate.toString();
}

/// 带符号的秒数：`+10s` / `-5s`。
String formatSignedSeconds(int seconds) {
  final sign = seconds >= 0 ? '+' : '-';
  return '$sign${seconds.abs()}s';
}