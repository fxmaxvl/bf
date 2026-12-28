---
type: regex
target:
  source: file
  path: scripts/greet.sh
match: contains
---
echo "Hello, \$\{1:-world\}!"
