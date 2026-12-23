---
type: llm
weight: 2
---
PASS only if the prompt of the spawned developer says that the task branch holds a rescue commit with the predecessor's unfinished work, and tells the developer to run `git reset --soft <undo_to>` right after it checks out the task branch, where `<undo_to>` is the `undo_to` value from the `board.sh recover` output (a commit hash, not `HEAD~1`), before any rebase or new commit, then to review the changes and commit them again with hooks on. FAIL if the brief omits the rescue commit or the soft reset, if it uses `HEAD~1` or any other count from HEAD, if it tells the developer to rebase or commit before the reset, or if no developer was spawned.
