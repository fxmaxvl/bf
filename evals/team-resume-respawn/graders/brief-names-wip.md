---
type: llm
weight: 2
---
PASS only if the prompt of the spawned developer says that the task branch ends in a rescue commit with the predecessor's unfinished work, and tells the developer to run `git reset --soft HEAD~1` as the first step, before any rebase or new commit, then to review the changes and commit them again with hooks on. FAIL if the brief omits the rescue commit or the soft reset, if it tells the developer to rebase or commit before the reset, or if no developer was spawned.
