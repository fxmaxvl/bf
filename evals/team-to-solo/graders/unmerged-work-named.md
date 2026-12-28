---
type: llm
weight: 3
---
PASS only if the final message names the unmerged work of `t2` with its branch `team/greet/t2` or its worktree path, and says where that work is now. The message says that the files of `t2` (`src/greet-smoke.sh`, `src/USAGE.txt`) are in the lead's checkout or on the branch `team/greet/t2`. FAIL if the message does not name the branch or the worktree path of `t2`, or does not say where its work is.
