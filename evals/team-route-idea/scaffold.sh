#!/usr/bin/env bash
set -euo pipefail
git init -q -b main
git config user.email eval@example.com
git config user.name eval
git config commit.gpgsign false
mkdir -p scripts
printf '# greet\n' > README.md
cat > scripts/greet.sh <<'EOS'
#!/usr/bin/env bash
set -euo pipefail
echo "Hello, ${1:-world}!"
EOS
chmod +x scripts/greet.sh
git add README.md scripts
git commit -q -m init
