#!/usr/bin/env bash
set -euo pipefail
git init -q -b main
git config user.email eval@example.com
git config user.name eval
git config commit.gpgsign false
mkdir -p scripts
mkdir -p data
printf '# daily report\n' > README.md
cat > data/sales.csv <<'EOS'
date,amount
2026-03-01,120
2026-03-01,80
2026-03-02,50
03/03/2026,200
03/03/2026,75
2026-03-04,310
2026-03-05 ,40
2026-03-05 ,60
EOS
cat > scripts/daily-report.sh <<'EOS'
#!/usr/bin/env bash
# Print the total sales for each day in data/sales.csv.
set -euo pipefail
cd "$(dirname "$0")/.."
for day in 2026-03-01 2026-03-02 2026-03-03 2026-03-04 2026-03-05; do
  total=$(awk -F, -v d="$day" '$1 == d { s += $2 } END { print s + 0 }' data/sales.csv)
  echo "$day $total"
done
EOS
chmod +x scripts/daily-report.sh
git add README.md data scripts
git commit -q -m init
