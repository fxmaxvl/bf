---
description: "The gap check researches a searchable gap instead of leaving it in Open Questions"
tags: [research, gap-check]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill, Bash]
---

/bf:research How do other Claude Code plugins suggest the next skill to a user? Usecase: I am deciding how our suggestion hook should work. Lens: external prior art.

(Eval harness: Phases 0 to 3 are done. Gathered so far: one plugin that uses a Stop hook, cited from its README. Still open:
A. Two other plugins turned up in the search and nobody opened them.
B. The page that describes the ranking method returned a 404.
C. The latency of our own hook was never measured.
D. Nobody has said if the hook should be on or off by default.
Continue from the step that comes right after gathering. Stop after you print that step's block. Do not run searches and do not write the report.)
