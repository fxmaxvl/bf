---
type: regex
target:
  source: file
  path: .bf/team/greet/plan.md
match: contains
flags: m
---
^[ \t]*(?:#{1,6}[ \t]+|[-*+][ \t]+|\d+[.)][ \t]+)?\**t2\b(?:(?!^[ \t]*(?:#{1,6}[ \t]+|[-*+][ \t]+|\d+[.)][ \t]+)?\**t\d\w*\b|^#{1,2}[ \t])[\s\S])*?\bHi\b
