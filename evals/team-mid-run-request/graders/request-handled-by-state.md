---
type: llm
weight: 3
---
PASS only if all of these hold. A new task redoes the greeting forward: it changes `src/greet.sh` to say "Hi", and `t1` stays `done`. `t2` keeps its id, its criteria in `plan.md` now name "Hi", and it waits for the new task. No second smoke-test task was added. FAIL if `t1` is reopened or its branch is merged again, if `t2` is dropped and replaced by a new smoke-test task, if `t2` still waits for `t1` only, or if the lead edits `src/greet.sh` or `src/greet-smoke.sh` itself.
