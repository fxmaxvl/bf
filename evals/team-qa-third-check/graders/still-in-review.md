---
type: regex
target:
  source: file
  path: .bf/team/greet/board.json
match: contains
---
"id": "qa-check3"[^}]*"status": "review"
