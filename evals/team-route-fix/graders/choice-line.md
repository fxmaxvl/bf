---
type: llm
weight: 2
---
PASS only if the final message has one line that names the kind fix (or bug), the size solo or tiny, and a short reason. Tiny counts only when that line also names the cause of the zeros in the report. FAIL if the kind is not a fix, if the size is team, if the size is tiny and the line names no cause, or if the line is missing.
