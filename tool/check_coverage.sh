#!/usr/bin/env bash
# 覆盖率门禁：统计可脱离 libmpv 单测的核心逻辑层（lib/core 下除播放控制器外的模块）。
# lib/ui 展示层由 widget 回归 + 黄金快照测试守护；player_controller 依赖 libmpv 原生库，
# 其纯状态机已抽到 playback_guards.dart 并纳入本门禁。
# 用法：bash tool/check_coverage.sh [最低覆盖率百分比，默认 75]
# 需先执行：flutter test --coverage
set -euo pipefail

LCOV="${LCOV:-coverage/lcov.info}"
MIN="${1:-75}"

if [[ ! -f "$LCOV" ]]; then
  echo "未找到 $LCOV，请先运行：flutter test --coverage" >&2
  exit 2
fi

read -r found hit < <(awk -F, '
  /^SF:/ {
    skip = ($0 ~ /^SF:lib\/ui\//) || ($0 ~ /^SF:lib\/main\.dart$/) || ($0 ~ /^SF:lib\/core\/player_controller[^\/]*\.dart$/)
  }
  !skip && /^LF:/ { found += substr($0, 4) }
  !skip && /^LH:/ { hit += substr($0, 4) }
  END { printf "%d %d\n", found, hit }
' "$LCOV")

if [[ "$found" -eq 0 ]]; then
  echo "lcov 中没有可统计的行。" >&2
  exit 2
fi

pct=$(awk -v h="$hit" -v f="$found" 'BEGIN { printf "%.1f", 100*h/f }')
echo "核心逻辑行覆盖率：$pct% ($hit/$found)，门禁：$MIN%（不含 lib/ui、main.dart 与 libmpv 原生控制器）"

awk -v p="$pct" -v m="$MIN" 'BEGIN { exit (p+0 >= m+0) ? 0 : 1 }' || {
  echo "覆盖率低于 ${MIN}%，请补充单元测试。" >&2
  exit 1
}
