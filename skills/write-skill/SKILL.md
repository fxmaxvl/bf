---
name: write-skill
description: Use when asked to create a new bf skill, author a SKILL.md, build a plugin skill, add a skill to the bf plugin, or write a skill from scratch.
model: opus
disable-model-invocation: false
suggest: false
argument-hint: "[skill name or description, e.g. 'deploy-checker' or 'a skill that reviews Jira tickets']"
allowed-tools: Read, Write, Edit, Grep, Glob
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first — it contains plugin-wide rules, including the **one-question-per-turn** rule that applies at every interactive point in this skill.

Meta-skill for authoring a new bf-style skill. Guides you from a rough idea to a ready-to-ship `skills/<name>/SKILL.md`.

## Process

### Phase 1 — Gather

Ask ONE question at a time (per plugin-main.md). Clarify in this order, stopping as soon as the answer is evident from context:

1. **What should the skill do?** — the core capability, trigger phrase, and expected output.
2. **Does it need interactive Q&A, or is it fully autonomous?** — determines whether to include a gather/clarify phase.
3. **Does it need scripts, agents, or external tools?** — determines `allowed-tools` and whether a companion script is warranted. Scripts are the right call for any deterministic operation (path computation, JSON state, stack detection, status parsing) — they run once and pass a compact result to Claude instead of burning tokens on inline derivation.
4. **What is the target model?** — default is `sonnet`; use `opus` or `fable` for multi-phase reasoning; `haiku` for cheap, fast tasks. A skill whose quality should follow the session's `/model` sets `inherit-model: true` instead of `model:`.
5. **Should the skill-suggestion hook ever suggest this skill to users?** — internal or maintainer skills answer no and get `suggest: false`.

Stop gathering when you have enough to fill all frontmatter fields and sketch the top-level sections.

### Phase 2 — Draft

Create `skills/<name>/SKILL.md` using the template below. Fill every placeholder; delete lines that do not apply.

Start by printing the banner (plain text, not a code block):

```
── bf:write-skill ───────────────────────────────────────
```

Then write the file.

### Phase 3 — Review

Run the checklist in the **Review Checklist** section against the drafted file. Fix every gap before declaring done.

Once the checklist passes, add a row for the new skill to the `## What's inside` table in `README.md`. The table has four columns — `Skill | Kind | What it does | When to use`:

```
| `/bf:<name> <hint>` | <Workflow | Oracle | Utility> | <one-line description of what it does> | <when to reach for it> |
```

Match the concise, action-oriented style of existing rows.

---

## Skill Structure

```
skills/
  <name>/
    SKILL.md        ← required; the skill entry point
    scripts/        ← optional; shell helpers called by the skill
    hooks/          ← optional; Claude Code hook installers
```

**Single-file default.** Keep everything in `SKILL.md` unless:
- The skill exceeds ~130 lines of prose, OR
- A reusable shell script would be called from multiple skills.

Existing single-file skills for reference: `skills/quick/SKILL.md`, `skills/decide/SKILL.md`, `skills/consilium/SKILL.md`.

**Token efficiency — move work to scripts.** This plugin prizes token frugality. Before writing inline model logic, ask: can a shell script do this deterministically? If yes, write the script. The payoff compounds across every invocation:

- `state-ops.sh` — manages build-state.json and computes all artifact paths once
- `init-probe.sh` — parses arguments + git state into JSON in one bash call
- `detect-stack.sh` — identifies test/lint commands without model inference
- `check-report-status.sh` — extracts STATUS from report blocks with grep

For bash commands that produce verbose output (git log, gh queries), pipe through a token-reducing proxy (e.g. `rtk`) where available. Every token saved in a repeated command is a token available for reasoning.

**Reuse before you write a script.** Before you write a script or helper function, apply the short form in the `reuse` convention, resolved via the Convention Lookup in `plugin-main.md`. Here L1 includes the plugin's own shared scripts, such as `skills/feature/scripts/read-block.sh`, `write-block.sh`, `state-ops.sh` and `skills/scan-conventions/scripts/resolve-conventions.sh`. Record each hit with its level tag and a one-line fit, as section 4 of `reuse.md` asks (for example `[L1 repo] skills/feature/scripts/read-block.sh: reads one block of the session log`). With no hit, give a one-line reason for writing a new script.

---

## SKILL.md Template

````markdown
---
name: <skill-name>
description: <see Description Requirements below>
model: <fable | opus | sonnet | haiku>
disable-model-invocation: false
suggest: true
argument-hint: "[free-form hint shown to user, e.g. 'idea or Jira URL']"
allowed-tools: Read, Write, Edit, Grep, Glob, Bash(git *), Bash(gh *)
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first.

<One-line purpose statement — what this skill does and when to use it.>

## On Invocation

<Steps to run immediately on invocation: verify context, set variables, print banner.>

Print banner (plain text):

```
── bf:<name> ───────────────────────────────────────────
```

## Phase 1 — <First Phase Name>

<Instructions. Reference convention lookup from plugin-main.md if you need dev/testing/architecture/code-review conventions.>

## Phase 2 — <Second Phase Name>

<...>

## Edge Cases & Errors

| Condition | Handling |
|-----------|----------|
| <condition> | <how to handle> |
````

A skill that must run on the session's model omits `model:` and sets `inherit-model: true`.
Only that marker exempts a skill from the audit's missing `model` finding.

The `suggest` key is for the skill-suggestion hook. `suggest: false` keeps the hook from naming the skill to users. Write the value as plain `true` or `false`, with no comment after it.

---

## Description Requirements

The `description:` field must:

- Be **third-person, action-trigger phrasing** — describe when the model should invoke the skill, not what it does internally.
- Start with "Use when…" or list trigger phrases (e.g. "Review code against…").
- Suit the skill-suggestion hook, which reads the description. The hook shows the text before the first em dash, semicolon or sentence end as the tip reason, and shows no reason when that text is over the length limit and has no comma to cut at. Keep that text short, with no contractions. Put each trigger phrase in single or double quotes, so the keyword check can match it.
- Match the style of existing descriptions:
  - `review`: "Review code against feature conventions and the complexity gate."
  - `autopilot`: "General autonomous wrapper — runs the core bf workflows (feature, quick, micro, review, design) without user input."
  - `quick`: "Quick workflow (refine → plan → execute → verify → finalize) — skips brainstorm and review-design."

---

## Edge Cases

| Condition | Handling |
|-----------|----------|
| Skill name already exists under `skills/` | Warn and ask whether to overwrite or choose a different name (one question). |
| Gather phase is ambiguous after 4 questions | Draft with best-guess values; mark uncertain fields with `<!-- TODO: clarify -->`. |
| User wants scripts but skill is already >130 lines | Create `skills/<name>/scripts/` and move the script logic there; note it in the file. |

---

## Review Checklist

Before finishing, verify each item. Fix any gap before marking done.

- [ ] **Frontmatter complete** — `name`, `description`, `model` (or `inherit-model: true`), `disable-model-invocation`, `argument-hint`, `allowed-tools` all present and filled.
- [ ] **suggest set on purpose** — `suggest: true` for a skill users should discover, `suggest: false` for an internal or maintainer skill. The key is optional and a missing key means true.
- [ ] **Reads plugin-main.md first** — the exact line `Read \`${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md\` first` appears as the first non-frontmatter line.
- [ ] **ONE-question-per-turn respected** — any interactive gather phase asks one question, then waits. No batched questions anywhere in the skill.
- [ ] **Single file unless justified** — no companion files created unless the skill exceeds ~130 lines or scripts are reusable across skills.
- [ ] **README updated** — a row for the new skill is added to the `## What's inside` table in `README.md`.
- [ ] **Deterministic ops are in scripts** — path computation, JSON reads, stack detection, and status parsing are in shell scripts rather than left to the model to derive inline. Token-heavy bash output is piped through a reducing proxy (e.g. `rtk`) where available.
- [ ] **Shared scripts reused** — each script or helper the skill needs records its reuse hit with a level tag, or gives a one-line reason it is new (see **Reuse before you write a script**).
- [ ] **Description is action-triggered** — starts with "Use when…" or equivalent trigger phrasing; not a description of internals.
- [ ] **Convention lookup used where relevant** — if the skill needs dev/testing/architecture/code-review conventions, it uses the 3-step lookup from plugin-main.md rather than hard-coding paths.
- [ ] **Parallel fan-out follows the convention** — if the skill spawns multiple sub-agents to work the same task in parallel, they are named (fleet-board legible), spawned in one message, awaited atomically, and do not message each other, per the **Parallel Fan-Out** section of `plugin-main.md`.
- [ ] **Banner printed on invocation** — skill prints `── bf:<name> ──…` as plain text (not in a code block) before doing any substantive work.
- [ ] **Edge cases listed** — at least a stub `## Edge Cases & Errors` table covering the most obvious failure modes.
- [ ] **Run once on a real input** — invoke the skill end to end on one real artifact (a real doc, branch or repo, not a fixture) before handing it to review. Structural checks pass on a skill that is still awkward to use; one real run surfaces that before review cycles are spent polishing its text. Note what the run changed, or that it changed nothing.
- [ ] **Free-form arguments reach scripts intact** — if the skill hands its arguments (paths, `#N`, URLs) to a script, write them to a file under `.bf/tmp/` with the Write tool and pass that file on stdin (**Script Input** in `plugin-main.md`), never on the command line or in a heredoc: the arguments are substituted into the text before the shell parses it, so a space splits a path, `#123` becomes a comment, a quote — even inside `"$ARGUMENTS"` — breaks the command, and a line equal to a heredoc terminator runs the rest as commands. Write smoke cases for a path with spaces, parentheses, a quote and a leading `#` in the same change that adds the script. The check below must print `clean`:

```bash
grep -nE 'bash .*\$ARGUMENTS' <new-skill-dir>/SKILL.md || echo "clean"
```
- [ ] **No foreign path namespaces** — a skill drafted from another plugin's file carries its path literals across silently. Run the check below; every hit must become `${CLAUDE_PLUGIN_ROOT}/...` or a path the skill documents as deliberately external.

```bash
grep -rn -e '.claude/skills' -e '.claude/plugins' -e '$HOME/.claude' <new-skill-dir> || echo "clean"
```
