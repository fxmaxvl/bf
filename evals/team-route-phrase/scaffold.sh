#!/usr/bin/env bash
set -euo pipefail
origin=$(mktemp -d)/origin.git
git init -q --bare "$origin"
git init -q -b main
git config user.email eval@example.com
git config user.name eval
git config commit.gpgsign false
git remote add origin "$origin"
mkdir -p scripts
printf '# hello\n' > README.md
cat > scripts/hello.sh <<'EOS'
#!/usr/bin/env bash
set -euo pipefail
echo "Hello, ${1:-world}!"
EOS
chmod +x scripts/hello.sh
git add README.md scripts
git commit -q -m init
git push -q -u origin main
