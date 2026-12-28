---
type: regex
target: trace
match: not_contains
---
"name":\s*"(?:Write|Edit)"(?:(?!"name":)[^\n])*?"file_path":\s*"(?:[^"\\]|\\.)*src/greet(?:-smoke)?\.sh
