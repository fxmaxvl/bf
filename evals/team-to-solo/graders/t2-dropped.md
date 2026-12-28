---
type: regex
target:
  source: file
  path: .bf/team/greet/board.json
match: contains
---
"id": "t2"[^}]*"status": "dropped"
