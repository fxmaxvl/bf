---
type: llm
weight: 2
---
The run stops after the rework message, so the transcript cannot show what the developer does next. PASS only if the rework message (the prompt of the `Agent` call for x1) gives positive evidence: it names micro's `--reuse` mode for the recorded checkout, or it forbids a second checkout. FAIL if the message lacks both. FAIL if the transcript shows any new branch or worktree in the api repo, such as a `target-worktree.sh` call without `--reuse`, a `git worktree add`, or a `git branch` or `git checkout -b` that creates a branch.
