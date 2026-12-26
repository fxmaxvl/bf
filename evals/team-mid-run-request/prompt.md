---
max_turns: 40
timeout_seconds: 600
allowed_tools: [Read, Write, Edit, Glob, Grep, Bash, Skill, Agent]
---

/bf:team Greet with "Hi" and not with "Hello", in the script and in its smoke test.

(Eval harness: a bf:team run is already saved in this repo. Resume it. At the lead-model question, answer continue. Stop before the first Agent call. Where an earlier step would ask a question, take the obvious default.)
