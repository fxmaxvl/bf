#!/usr/bin/env bash
set -euo pipefail
git init -q -b main
git config user.email eval@example.com
git config user.name eval
git config commit.gpgsign false
mkdir -p scripts
printf '# minutes\n' > README.md
cat > scripts/minutes.sh <<'EOS'
#!/usr/bin/env bash
# Print the number of minutes in the given number of hours.
set -euo pipefail
hours=${1:?usage: minutes.sh HOURS}
echo $((hours * 50))
EOS
chmod +x scripts/minutes.sh
git add README.md scripts
git commit -q -m init
