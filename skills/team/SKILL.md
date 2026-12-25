---
name: team
description: "Use when work is big enough to split across several developers — 'run this as a team', 'team lead with developers', 'split this across agents', 'swarm this feature', 'continue this branch as a team', 'build a POC with a team'. The work can be a new feature, a fix, continuing an existing branch or PR, a change across several repos, or a POC with no git. It first maps the repos, any knowledge repo, and any spec framework such as OpenSpec, and follows them. A lead interviews you as the product owner, plays back the goal and the definition of done for one approval, plans the tasks itself, and runs developer agents in parallel, each on a real bf skill in its own worktree or POC subfolder. It adds a product manager, a researcher or QA when a named gap needs one. It answers their questions, reviews and accepts every task itself, runs the complexity review once per repo when that repo's tasks are merged, adds tasks for gaps, and reports only when the definition of done is met. The lead writes no code."
inherit-model: true
disable-model-invocation: false
suggest: true
argument-hint: "<idea, issue, branch, PR or spec path> [POC] [definition of done] [--review-plan]"
allowed-tools: Read, Write, Edit, Grep, Glob, Agent, SendMessage, TaskStop, ToolSearch, Skill, Bash(bash *), Bash(git *), Bash(gh *), Bash(sleep *)
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first.

Then read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/lead.md` and follow it. It holds the body that
this SKILL.md had before, and it starts with this banner:

```
── bf:team ─────────────────────────────────────────────
```

In that file, the plugin root variable stays unexpanded and stands for `${CLAUDE_PLUGIN_ROOT}`. Its
ARGUMENTS placeholder stands for this input:

$ARGUMENTS
