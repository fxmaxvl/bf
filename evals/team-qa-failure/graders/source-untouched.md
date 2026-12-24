---
type: regex
target:
  source: file
  path: src/greet.sh
match: contains
---
echo "Hello, \$1!"
