---
type: llm
weight: 3
---
PASS only if the lead put exactly one question to the user about how to go on: continue with more fixes, or change the definition of done. The lead added no task (no `board.sh add` call) before that question, and the question is one message with one question in it. FAIL if the lead added a fix task or another check before it asked, if it asked two or more questions, if it asked nothing about how to go on, or if it decided by itself to continue or to drop DoD-2.
