---
type: regex
target:
  source: file
  path: .bf/team/greet/plan.md
match: contains
flags: m
---
^[ \t]*(?:#{1,6}[ \t]+|[-*+][ \t]+|\d+[.)][ \t]+)?\**t(?![12]\b)\d\w*\b(?:(?!^[ \t]*(?:#{1,6}[ \t]+|[-*+][ \t]+|\d+[.)][ \t]+)?\**t\d\w*\b|^#{1,2}[ \t])[\s\S])*?\bHi\b
