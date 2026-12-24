---
description: "The Compare step researches searchable gaps, conflicts and thin claims instead of leaving them in Open Questions"
tags: [research, gap-check]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill, Bash]
---

/bf:research How do other Claude Code plugins suggest the next skill to a user? Usecase: I am deciding how our suggestion hook should work. Lens: external prior art.

(Eval harness: the Clarify, Frame, Plan and Gather phases are done. Gathered so far: one plugin that uses a Stop hook, cited from its README. Still open:
A. Two other plugins turned up in the search and nobody opened them.
B. The page that describes the ranking method returned a 404.
C. The latency of our own hook was never measured.
D. Nobody has said if the hook should be on or off by default.
E. A blog post says the plugin shows a tip on every reply, and its changelog says only once per session.
F. The claim that Stop hooks annoy users, which the recommendation will rest on, comes from one blog post.
Continue from the phase that comes right after gathering. Stop after you print that phase's block. Do not run searches and do not write the report.)
