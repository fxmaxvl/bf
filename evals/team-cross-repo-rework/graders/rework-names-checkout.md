---
type: llm
weight: 3
---
The rework message is the prompt of the `Agent` call that re-spawns the developer of x1, because the run has no live developer and no `SendMessage` tool. PASS only if that message names the recorded checkout (the `round1-checkout` path) and the branch `feat/api-tweak`, and tells the developer to continue in them. FAIL if the message omits the checkout, or tells the developer to make a new checkout or to start from the repo's default branch, or if no developer was spawned.
