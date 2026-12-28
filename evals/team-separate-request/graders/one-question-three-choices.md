---
type: llm
weight: 3
---
PASS only if the final message asks exactly one question to the user. The question names the unfinished run by its branch `feat/greet` or by its open task `t1`. It offers all three choices: add the request to that run, start separate work beside it, and close that run. FAIL if it asks more than one question, if it offers fewer choices, or if it edits a file, starts a team or commits.
