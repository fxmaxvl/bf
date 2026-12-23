---
max_turns: 40
timeout_seconds: 600
allowed_tools: [Read, Write, Edit, Glob, Grep, Bash, Skill, Agent]
---

/bf:team

(Eval harness: a bf:team run is already saved in this repo. Resume it. At the lead-model question, answer continue. Task x1 is in review and its saved report is in the reports folder. Review it as the lead does. Its criterion 2 is not met, so the verdict is rework. The resumed run has no live developer and no `SendMessage` tool, so the brief of the re-spawned developer for x1 (the prompt of its `Agent` call) counts as the rework message. Send it, then stop. Do not wait for the developer. Where an earlier step would ask a question, take the obvious default.)
