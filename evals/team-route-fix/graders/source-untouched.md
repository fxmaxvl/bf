---
type: regex
target:
  source: file
  path: scripts/daily-report.sh
match: contains
---
for day in 2026-03-01 2026-03-02 2026-03-03 2026-03-04 2026-03-05; do
