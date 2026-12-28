---
type: regex
target:
  source: file
  path: .bf/team/greet/board.json
match: contains
---
"id": "t2"[^}]*"deps": \[[^\]]*"(?!t1")[A-Za-z0-9_-]+"
