#!/usr/bin/env bash
# 覆盖率门禁：从 coverage/lcov.info 计算行覆盖率，低于阈值则失败。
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
  /^LF:/ { found += substr($0, 4) }
  /^LH:/ { hit += substr($0, 4) }
  END { printf "%d %d\n", found, hit }
' "$LCOV")

if [[ "$found" -eq 0 ]]; then
  echo "lcov 中没有可统计的行。" >&2
  exit 2
fi

pct=$(awk -v h="$hit" -v f="$found" 'BEGIN { printf "%.1f", 100*h/f }')
echo "行覆盖率：$pct% ($hit/$found)，门禁：$MIN%"

awk -v p="$pct" -v m="$MIN" 'BEGIN { exit (p+0 >= m+0) ? 0 : 1 }' || {
  echo "覆盖率低于 ${MIN}%，请补充单元测试。" >&2
  exit 1
}
