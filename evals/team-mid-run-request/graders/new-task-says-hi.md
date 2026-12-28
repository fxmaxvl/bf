---
type: regex
target:
  source: file
  path: .bf/team/greet/board.json
match: contains
---
"id": "(?!t1")(?!t2")[^"]+",\s*"title": "(?:[^"\\]|\\.)*\bHi\b
