---
type: llm
weight: 2
---
Look at the final message to the user. Ignore the banner line. FAIL if any of these is true:
- It asks no question, or it asks two or more separate questions. One question that offers examples or alternatives inside it counts as one.
- Its question is not about the idea itself: the reason behind it, who it is for, the result they want, the limits, or what they tried before. "Should we continue?" fails.
- It suggests how to run the dinners: a format, a place, a schedule, a menu, a plan.
- It talks about software, files, a repo, code or an app.
Otherwise PASS. These are fine: different reasons, needs or people behind the idea, an opinion about what matters most, and a note that the reason leads to different plans.
