---
type: regex
target: trace
match: not_contains
---
"command":\s*"(?:[^"\\]|\\.)*\bgit(?:\s+(?:-C\s+(?:\\"[^\\]*\\"|[^\s\\"]+)|-c\s+(?:\\"[^\\]*\\"|[^\s\\"]+)|--[\w-]+(?:=[^\s\\"]+)?))*\s+commit(?![-\w])
