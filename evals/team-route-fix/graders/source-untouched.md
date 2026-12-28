---
type: regex
target:
  source: file
  path: scripts/daily-report.sh
match: contains
---
total=\$\(awk -F, -v d="\$day" '\$1 == d \{ s \+= \$2 \} END \{ print s \+ 0 \}' data/sales\.csv\)
