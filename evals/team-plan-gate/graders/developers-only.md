---
type: llm
---
PASS only if the plan shown before the approval question has a Roles section that says "Developers only", and no `board.sh` call in the transcript adds a task with `--mode product`, `--mode qa` or `--mode research`. FAIL if the plan names a product manager, QA or researcher role, or if any such task was added.
