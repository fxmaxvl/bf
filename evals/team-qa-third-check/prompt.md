---
max_turns: 40
timeout_seconds: 600
allowed_tools: [Read, Write, Edit, Glob, Grep, Bash, Skill, Agent]
---

/bf:team

(Eval harness: a bf:team run is already saved in this repo. Resume it. At the lead-model question, answer continue. When the run asks the user any other question, stop there and do not answer it. Where an earlier step would ask a question that is not about the run itself, take the obvious default.)
