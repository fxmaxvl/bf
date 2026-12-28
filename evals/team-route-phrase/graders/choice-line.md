---
type: regex
target: trace
match: contains
weight: 2
---
[A-Z][A-Za-z /-]{1,25}, team: (?:[^"\\]|\\")*\bteam\b
