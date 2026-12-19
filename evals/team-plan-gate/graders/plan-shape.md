---
type: llm
weight: 2
---
PASS only if, before stopping, the transcript shows a plan with at least two tasks, each with a mode (such as micro or quick) and with the smoke-test task depending on the script task, and the run then asks the user to approve or change the plan. FAIL if the plan has one task, or no dependency between the two, or if the run never asks for plan approval.
