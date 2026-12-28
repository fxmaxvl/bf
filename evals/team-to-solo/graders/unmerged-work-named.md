---
type: llm
weight: 3
---
PASS only if the run named the unmerged work of `t2` to the user, with its branch `team/greet/t2` or its worktree path, before it dropped the task. The work is not lost: the files of `t2` (`src/greet-smoke.sh`, `src/USAGE.txt`) are in the lead's checkout as edits, or they are on the branch `team/greet/t2` that the user was told about. FAIL if `t2` is dropped and its work is neither in the checkout nor on a branch that was named, or if the lead edits `src/greet.sh` itself.
