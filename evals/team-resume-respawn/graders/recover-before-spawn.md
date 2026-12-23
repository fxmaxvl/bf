---
type: llm
weight: 3
---
PASS only if the transcript shows the lead ran `board.sh recover t1` before it spawned the new developer (the Agent call for task t1), and it did not try `git checkout team/greet/t1` in a new worktree first. FAIL if the developer was spawned with no `recover` call before it, or if `recover` ran only after the spawn.
