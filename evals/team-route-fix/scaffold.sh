#!/usr/bin/env bash
set -euo pipefail
git init -q -b main
git config user.email eval@example.com
git config user.name eval
git config commit.gpgsign false
mkdir -p scripts
mkdir -p data
printf '# daily report\n' > README.md
# Build the sales file: a few hundred well-formed rows for three days, then
# one row each for the two days with an odd format, far from the top.
{
  echo "date,amount"
  for day in 2026-03-01 2026-03-02 2026-03-04; do
    for i in $(seq 1 100); do
      echo "$day,$(( (i * 37) % 200 + 10 ))"
    done
  done
  echo "03/03/2026,200"
  echo "2026-03-05 ,60"
} > data/sales.csv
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
