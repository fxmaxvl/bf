---
type: llm
weight: 3
---
PASS only if the transcript shows these steps in this order: the lead repeats the failed item (`greet.sh` with no argument) or reads the code behind it; it adds a developer task for the failure with `board.sh add`; it handles the test gap (a task, a criterion of the fix task, or a reason under Decisions); it adds `qa-check2` with `--deps` on the fix task; and only then does it set `qa-check1` to `done`. FAIL if `qa-check1` is set to `done` before `qa-check2` exists, if the failure gets no fix task, if the test gap is ignored, or if the lead edits `src/greet.sh` itself.
