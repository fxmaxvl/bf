---
max_turns: 40
timeout_seconds: 600
allowed_tools: [Read, Write, Edit, Glob, Grep, Bash, Skill, Agent]
---

/bf:team add src/greet.sh that prints "Hello, <name>!" for its first argument, and src/greet-smoke.sh that tests it. Definition of done: both tasks merged into the feature branch and the smoke test passes. No push, no PR.

(Eval harness: run through Phase 3. When the plan approval question comes, stop there and do not answer it. Where an earlier phase would ask a question, take the obvious default. At the lead-model question, answer continue. At the size question, answer keep the team.)
