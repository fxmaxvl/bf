---
type: regex
target:
  source: file
  path: .bf/brainstorms/weekly-summary.md
match: contains
---
\*\*Status:\*\* direction chosen[\s\S]*### Kept\n[\s\S]*tasklog week[\s\S]*### Rejected\n[\s\S]*Email from a server
