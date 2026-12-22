---
name: feature
description: Orchestrate the full brainstorm → plan → execute workflow with review gates between phases.
model: opus
disable-model-invocation: false
argument-hint: [--quick] [--team] [idea description, Jira ticket URL, or GH-ISSUE:<number>]
allowed-tools: Read, Write, Grep, Glob, Agent, Bash(git *), Bash(gh *), Bash(bash *), mcp__*__jira__*
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first — it contains plugin-wide rules that apply to this skill.

Orchestrate the full development workflow for a feature. Manage state via `.bf/sessions/build-state.json` and delegate to existing skills with approval gates between each phase. By default the post-verify audit stack (complexity-gate + consistency-gate + review-impl) runs as three concurrent Agent calls; `"parallel_audit": false` in `~/.bf/config.json` runs it sequentially instead.

## Artifacts Directory

All build artifacts (spec, plan, todo, backlog, build-state.json) live in `<project_root>/.bf/sessions/`. `project_root` is always the **git repository root** — resolved via `git rev-parse --show-toplevel` (NOT the current working directory, NOT a package subdirectory, NOT `~/.claude/`). The directory is created via `mkdir -p` during init and the state file is removed at the end of finalization.

## Sub-skill Resolution

Phase sub-skills (brainstorm, plan, do-todo, etc.) are **not registered** with the Skill tool and cannot be invoked via `Skill(name)`. Always locate them by their SKILL.md path. Top-level skills (`bf:feature`, `bf:quick`) ARE registered and CAN be invoked via `Skill(name)`.

**The sub-skill's SKILL.md must be read before that phase executes — by whoever executes it: the orchestrator for an inline phase, the spawned agent for an Agent phase.** Never skip it and proceed directly to writing code or running commands. The sub-skill files contain the authoritative instructions for each phase — ignoring them causes missed quality gates, wrong outputs, and broken flows.

Sub-skill SKILL.md files are bundled with the plugin. Prepend `${CLAUDE_PLUGIN_ROOT}/skills/` to the path column in the routing table below to get the absolute path (e.g., `${CLAUDE_PLUGIN_ROOT}/skills/feature/brainstorm/SKILL.md`).

**Invocation patterns:**

Follow **Sub-skill Invocation** in `plugin-main.md`. Inline is for sub-skills that need user interaction. Results from Agent sub-skills come back through files.

## Model Routing

Each sub-skill declares a `model` field in its SKILL.md frontmatter. When delegating to a sub-skill via the Agent tool, **always pass the declared model**. The current routing:

| Sub-skill | SKILL.md path | Invocation | Model | Rationale |
|-----------|---------------|------------|-------|-----------|
| brainstorm (gather) | `feature/brainstorm/SKILL.md` | Inline | — | Interactive Q&A — must stay in main conversation |
| brainstorm/generate | `feature/brainstorm/generate/SKILL.md` | Agent | opus | Spec synthesis from Q&A — reasoning-heavy, no interaction needed |
| refine | `feature/refine/SKILL.md` | Inline | — | Interactive Q&A — must stay in main conversation (quick mode only) |
| review-design | `feature/review-design/SKILL.md` | Agent | opus | Architectural analysis — produces report, no user interaction |
| review-design/fix | `feature/review-design/fix/SKILL.md` | Agent | sonnet | Applies spec fixes — execution task |
| research | `feature/research/SKILL.md` | Agent | sonnet | Read-only codebase scan — surfaces reuse candidates and local conventions before planning |
| plan | `feature/plan/SKILL.md` | Agent | opus | Deep reasoning for TDD blueprints |
| do-todo | `feature/do-todo/SKILL.md` | Agent | sonnet | Fast, execution-focused coding |
| verify | `feature/verify/SKILL.md` | Agent | sonnet | Quality gates — runs tests (monorepo-aware) and lint with auto-fix |
| review-impl | `feature/review-impl/SKILL.md` | Agent | opus | Implementation analysis — produces report, no user interaction |
| review-impl/fix | `feature/review-impl/fix/SKILL.md` | Agent | sonnet | Applies code fixes — execution task |
| complexity-gate | `feature/complexity-gate/SKILL.md` | Agent | opus | Complexity analysis — advisory on spec and plan, blocking scan after verify |
| consistency-gate | `feature/consistency-gate/SKILL.md` | Agent | opus | Consistency analysis — advisory on spec and plan, blocking scan after verify |
| quality-gate | `feature/quality-gate/SKILL.md` | Inline | sonnet | Resolve test and lint commands; write Quality Gates section (plan phase) or output commands (verify phase) |
| collect-todos (Phase 7, optional) | `feature/collect-todos/SKILL.md` | Agent | sonnet | Mechanical scanning task — skipped if user declines |

**Phase 6 (Finalize) and Phase 8 (Cleanup) are executed directly by the orchestrator** — they have no sub-skill files. The finalize logic is defined inline in this file (see Phase 6 below).

## Utility Sub-skills

Utility sub-skills are not tied to any phase. They can be invoked on-demand at any point in the workflow — typically when the user wants to explore an idea or decision before proceeding.

The discuss utility sub-skill is at `${CLAUDE_PLUGIN_ROOT}/skills/discuss/SKILL.md`.

| Sub-skill | SKILL.md path | Invocation | Model | When to use |
|-----------|---------------|------------|-------|-------------|
| discuss | `discuss/SKILL.md` | Inline | opus | Explore a question or design decision via dialogue before committing to a direction |

## Status Banners

At the start of every phase, print a banner to the conversation so the user knows where they are. Use this exact format:

```
── bf:feature | Name ───────────────────────────────
```

For example: `── bf:feature | Plan ───────────────────────────────`

Print the banner as plain text (not in a code block). Do this before any other work in the phase.

## Phase Flow

**Legend:**
- `[auto]` — proceeds without asking
- `[GATE]` — stops and waits for user approval
- `⇄ fix` — per-cycle "fix these concerns?" stop inside review loops

**Full mode** (`parallel_audit=false`):
```
init → brainstorm → [auto] review-design ⇄ fix → [auto] research → [auto] plan → [GATE] execute → [auto] verify → [auto] complexity+consistency ⇄ fix → [auto] review-impl ⇄ fix → [auto] verify (silent) → [GATE: ready + todos?] finalize (commit/push/ticket) → collect-todos? → cleanup → done
```

**Full mode** (default — `parallel_audit=true`):
```
init → brainstorm → [auto] review-design ⇄ fix → [auto] research → [auto] plan → [GATE] execute → [auto] verify → [auto] audit-stack (complexity ‖ consistency ‖ review-impl) ⇄ fix → [auto] verify (silent) → [GATE: ready + todos?] finalize (commit/push/ticket) → collect-todos? → cleanup → done
```

**Quick mode** (invoked via `/bf:feature --quick`, `parallel_audit=false`):
```
init → refine → [auto] research → [auto] plan (from Q&A) → [GATE] execute → [auto] verify → [auto] complexity+consistency ⇄ fix → [auto] review-impl ⇄ fix → [auto] verify (silent) → [GATE: ready?] finalize (commit/push/ticket) → cleanup → done
```

**Quick mode** (default — `parallel_audit=true`):
```
init → refine → [auto] research → [auto] plan → [GATE] execute → [auto] verify → [auto] audit-stack (complexity ‖ consistency ‖ review-impl) ⇄ fix → [auto] verify (silent) → [GATE: ready?] finalize (commit/push/ticket) → cleanup → done
```

Quick mode skips **only** brainstorm and review-design. Every other phase — refine, research, plan, execute, verify, audit (complexity + consistency), review-impl, verify (silent), finalize — is **mandatory** regardless of how simple or obvious the fix appears. `skip_plan_gates` can turn off only the advisory plan gates inside Phase 3; no phase is skipped. Do not collapse, merge, or skip phases because the task looks trivial. The phases exist as quality gates that apply at all complexity levels.

## On Invocation

1. **Probe arguments and git state:**
   Write `$ARGUMENTS` exactly as given, with the Write tool, to `<working directory>/.bf/tmp/feature-args.txt` (an empty file when there are no arguments). Then run the script with that file on stdin. Never put the arguments in a heredoc: a line in them that matches the terminator ends it, and the lines after it run as commands.

```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/init-probe.sh" < "<working directory>/.bf/tmp/feature-args.txt"
   ```
   The script outputs JSON with:
   - `quick` — whether `--quick` was present
   - `team` — whether `--team` was present (a bf:team developer runs this skill; see **Team mode**)
   - `gh_issue` — GitHub issue number or `null`
   - `jira_key` / `jira_url` — Jira ticket key and URL or `null`
   - `idea` — the clean idea text (all flags and markers stripped)
   - `current_branch`, `main_branch`, `is_main` — git branch state
   - `base_ref` — the ref to diff against, from `changed-packages.sh --print-base` (the `origin/HEAD` target first, then `origin/main`, `origin/master`, `main`, `master`), so the spot-check and the gates use the same base
   - `has_state` — whether `build-state.json` already exists
   - `state_matches` — `false` when the state belongs to another run (different idea, issue, ticket or mode, or a non-feature mode); empty arguments always match
   - `project_root` — git repository root

   The script also prints `rework` and `archive_done`. This skill and bf:quick ignore both, because only bf:micro reads them.

2. If `has_state` is `true` and `state_matches` is `false`: read the state's `slug`, `idea` and `mode` with `state-ops.sh`, show them, and ask one question: "A build-state from another run exists. Resume it, archive it and start fresh, or abort?" If the read returns `"corrupt": true`, say the state is unreadable and offer only archive or abort; do the same when its `mode` is not `full` or `quick`, since this skill cannot run another skill's phases. Resume: continue with step 3 using that state. Archive: `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" --archive` (moves it and its session log, temp and baseline files to `.bf/sessions/archive/`, never overwriting), then proceed to Phase 0. Abort: exit.

3. If `has_state` is `true`: run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh"` to load state and resume:
   - If `phase_status` is `"awaiting_approval"`:
     - If `phase` is `"finalize"`: re-ask the pre-finalization gate per Phase 6 step 2 (one question in quick mode, two in full mode). If not ready: exit. If ready: set `phase_status` to `"in_progress"` and save `collect_todos` and `commit_only` per Phase 6 step 2. In quick mode `collect_todos` is `false`. Then continue Phase 6 from step 3, and skip the silent verify, because it already passed.
     - Otherwise: ask "Paused before [current phase]. Ready to proceed?" — if yes, set `phase_status` to `"in_progress"`, update state, execute the current phase; if no, exit
   - Otherwise: resume the current phase from where it left off. **Note:** when `parallel_audit` is `true`, `phase=verify phase_status=in_progress` after Phase 4.5 completes means the orchestrator is about to enter the audit-stack fan-out in Phase 4.75 — resume goes directly into Phase 4.75 (not a mid-fan-out partial state). When `parallel_audit` is `false`, `phase=review-impl phase_status=in_progress` means the sequential complexity+consistency gates in Phase 4.75 are complete — resume re-enters Phase 5 as usual. If `pending_fixes` is non-null, do not redo the scan: apply the transient-error rule in **Error Recovery** (re-spawn the fix agent of the current loop — Phase 5 when `phase=review-impl`, else Phase 4.75 — with only those IDs), then continue that loop at its step 1.

4. If `has_state` is `false`: proceed to Phase 0 (init).

## Phase 0 — Init

Print banner: `── bf:feature | Init ───────────────────────────────`

Use the `init-probe.sh` output from On Invocation (do **not** re-run it).

0. **Check for a dirty working tree.** Run `git status --short`. If there are modified or untracked files, summarize them (group by status: modified / untracked / staged) and ask: "Your working tree has uncommitted changes. Do you want to stash them before we start, or keep them in scope?" Wait for the answer before proceeding. If the user chooses to stash, run `git stash push -m "pre-session stash"` and confirm.

1. **Determine slug:**
   - If `gh_issue` is not null: set slug to `gh-<gh_issue>-<short-description>` (e.g., `gh-12-token-refresh`)
   - If `jira_key` is not null:
     - Invoke the `jira` skill to verify Jira MCP tools are available. If not available, stop.
     - Set slug to `<jira_key>-<short-description>` (e.g., `PROJ-123-dark-mode`)
     - Invoke the `jira` skill: `transition-to(jira_key, "In Progress")`
   - Otherwise: derive a short kebab-case slug from `idea` (e.g., "add dark mode" → "dark-mode")

2. **Branch selection** — use `current_branch`, `main_branch`, and `is_main` from `init-probe.sh`:
   - If `is_main` is `true`: create and checkout `feat/<slug>`
   - If `is_main` is `false`: ask the user — "You are on `<current_branch>`. Do you want to continue working here, or create a new branch `feat/<slug>` from `<main_branch>`?"
     - If the user chooses to continue: stay on the current branch; derive slug from branch name (strip `feat/` prefix if present)
     - If the user chooses a new branch: create and checkout `feat/<slug>` from `<main_branch>`

5. Initialize state. Build the argument list from what was detected above:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" --init \
  --slug "<slug>" \
  --idea "<idea>" \
  [--mode quick]                           # only if --quick flag was detected \
  [--jira-key PROJ-123 --jira-url <url>]   # only if Jira ticket detected \
  [--gh-issue 42]                          # only if GitHub issue detected
```

   When `team` is true, run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" team=true` right after. A resume has no arguments, so later phases read `team` from state.

   The script creates `.bf/sessions/build-state.json`, computes `build_timestamp` in `YYYYMMDDTHH` format, and outputs JSON with `slug`, `build_timestamp`, `mode`, `paths.*`, `jira`, and `github_issue` — use these values for the rest of the session instead of re-reading state. The output also includes `parallel_audit` (boolean, sourced from `~/.bf/config.json`, defaults to `true`). Remember this value — phases 4.75 and 5 use it to decide whether to fan out the audit stack concurrently. It also includes `auto_fix_style` (same source, defaults to `false`), which Phases 4.75 and 5 use, and `skip_plan_gates` (same source, defaults to `false`), which Phase 3 uses.

6. **Stub the session log.** Immediately after `state-ops.sh --init`, create `paths.session_log` with empty block headers so the file is visible from the start of the session:

```
## Decisions

## Spec

## Context

## Plan

## Todo

## Backlog

## Deployment
```

   This makes the session log a forcing function rather than a retroactive artifact — it exists as soon as the session starts and agents simply append content to the blocks they own.

7. Proceed to Phase 1 (brainstorm for full mode, refine for quick mode).

**Artifact layout:** Each session produces two files (see `plugin-main.md` for the Block I/O conventions):
- `<build_timestamp>-<slug>-session-log.md` (`paths.session_log`) — persistent blocks: Spec, Context, Plan, Todo, Backlog, Deployment, Decisions
- `<build_timestamp>-<slug>-temp.md` (`paths.temp`) — ephemeral blocks: QA, Design Report, Implementation Review, Complexity Report, Consistency Report; deleted at cleanup

Use `paths.*` from `state-ops.sh` instead of constructing paths manually.

**Feature flags:** `parallel_audit` — when `true`, Phases 4.75 and 5 collapse into a single 3-way concurrent fan-out (complexity-gate + consistency-gate + review-impl). See Phase 4.75 for details. `auto_fix_style` — when `true`, Phases 4.75 and 5 fix style-only findings without asking. `skip_plan_gates` — when `true`, Phase 3 skips its two advisory plan gates; the code-stage gates and review-impl always run.

**Team mode.** When `team` (from the `state-ops.sh` read) is true, a bf:team developer runs this skill, and the lead runs the complexity gate once per repo after all of that repo's tasks merge. Never spawn `complexity-gate` in this run: drop it from every fan-out (Phase 2 step 5, Phase 3 step 2, Phase 4.75 and `references/sequential-audit.md`), and do not empty, check or read `## Complexity Report`. The Phase 4.75 fan-out becomes two-way (consistency ‖ review-impl). Every other gate runs as written. Before the first fan-out that drops it, append `- Team mode: complexity-gate skipped; the bf:team lead runs it per repo.` to the `## Decisions` block of `paths.session_log` (Block Writing Pattern, accumulate). The lead's phase check reads it.

## Phase 1 — Brainstorm (full mode only)

Print banner: `── bf:feature | Brainstorm ───────────────────────────────`

Skipped entirely in quick mode — quick mode uses Phase 1Q (Refine) instead.

### Resuming from `waiting_answer`
If state has `phase` = `"brainstorm"` and `phase_status` = `"waiting_answer"`:
1. Invoke the `jira` skill: `check-for-answers(jira.ticket_key, jira.pending_questions)`
2. If all questions are answered in Jira: clear `jira.pending_questions`, set `phase_status` to `"in_progress"`, and continue the brainstorm with the new answers
3. If some questions are still unanswered in Jira: show the user the pending questions and ask — "No answer on Jira yet for these. Do you have the answers yourself, or should we keep waiting?"
   - If the user provides answers: use them, clear `jira.pending_questions`, set `phase_status` to `"in_progress"`, and continue the brainstorm
   - If the user wants to keep waiting: remain in `waiting_answer`

### If `jira.enabled` is `true`:
1. Invoke the `jira` skill: `read-ticket(jira.ticket_key)` to fetch the ticket's description, comments, and context
2. Synthesize an overall description from the ticket content
3. Read `feature/brainstorm/SKILL.md` and follow its instructions **inline** (in the current conversation) with the synthesized description
   - Runs in the main conversation — user interaction is fully available
   - Gather appends the `## QA` block to `.bf/sessions/<build_timestamp>-<slug>-temp.md`
4. Dispatch `feature/brainstorm/generate/SKILL.md` as an Agent (model: opus) to produce the spec from the Q&A

### If `jira.enabled` is `false`:
1. Read `feature/brainstorm/SKILL.md` and follow its instructions **inline** (in the current conversation) with the idea from state
   - Runs in the main conversation — user interaction is fully available
   - Gather appends the `## QA` block to `.bf/sessions/<build_timestamp>-<slug>-temp.md`
2. Dispatch `feature/brainstorm/generate/SKILL.md` as an Agent (model: opus) to produce the spec from the Q&A

### Escalating questions to Jira
If during brainstorm the user cannot answer a clarifying question and asks to post it to Jira (`jira.enabled` must be `true`):
1. Invoke the `jira` skill: `ask-author(jira.ticket_key, questions)` — this tags the ticket author and posts the questions as a comment
2. Save the questions to `jira.pending_questions` in state
3. Set `phase_status` to `"waiting_answer"`
4. Tell the user: "I posted the questions to the Jira ticket. Run `/bf:feature` again later to check for answers."

### In all cases:
After the generate agent completes (it appends the `## Spec` block to `paths.session_log`):
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" \
     artifacts.spec="<build_timestamp>-<slug>-session-log.md" \
     phase=review-design phase_status=in_progress
   ```
   Proceed immediately to Phase 2 (no approval gate)

## Phase 1Q — Refine (quick mode only)

Print banner: `── bf:feature | Refine ───────────────────────────────`

Skipped entirely in full mode — full mode uses Phase 1 (Brainstorm) instead.

1. Read `feature/refine/SKILL.md` and follow its instructions **inline** (in the current conversation) with the idea from state
   - Runs in the main conversation — user interaction is fully available
   - Appends the `## QA` block to `.bf/sessions/<build_timestamp>-<slug>-temp.md`
2. After refine completes:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=research phase_status=in_progress
   ```
   Proceed immediately to Phase 1.5 (no approval gate)

## Phase 2 — Review Design (full mode only)

Print banner: `── bf:feature | Review Design ───────────────────────────────`

Skipped entirely in quick mode.

Run up to 3 analyze → fix cycles:

1. Dispatch `feature/review-design/SKILL.md` as an Agent (model: opus)
2. Run: `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/check-report-status.sh" "<paths.temp>" --block "## Design Report"`
3. If output is `PASS`: proceed to step 5
4. If output is `CONCERN`:
   - Show the concerns to the user
   - Ask: "Should I fix these concerns?"
   - If yes: dispatch `feature/review-design/fix/SKILL.md` as an Agent (model: sonnet), then go back to step 1
   - If no (user accepts as-is): proceed to step 5
   - If this was already the 3rd cycle: tell the user "Max review cycles reached. Review the spec manually." and stop
5. Run both gates on the spec in parallel per the **Parallel Fan-Out** convention in `plugin-main.md` — named so they show on the fleet board, dispatched in one message, both awaited before you proceed (phase is still `review-design` — both skills auto-detect spec advisory mode):
   Before the spawn, empty both gates' report blocks so a block from an earlier phase cannot pass for this run's report: `: | bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/write-block.sh" <paths.temp> --block "<header>"` for `## Complexity Report` and `## Consistency Report`.
   - `complexity-gate`: dispatch `feature/complexity-gate/SKILL.md` as an Agent (model: opus)
   - `consistency-gate`: dispatch `feature/consistency-gate/SKILL.md` as an Agent (model: opus)
   Start the silent-agent watch from **Parallel Fan-Out** after the spawn.
   Show findings from both to the user. Always proceed regardless of outcome — findings here are advisory only.
6. ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=research phase_status=in_progress
   ```
7. Proceed immediately to Phase 2.5 (no approval gate)

## Phase 2.5 / 1.5 — Research

Print banner: `── bf:feature | Research ───────────────────────────────`

Runs in both modes. Runs after review-design (full) or after refine (quick) — always before plan.

1. Dispatch `feature/research/SKILL.md` as an Agent (model: sonnet)
2. When it completes (it appends `## Context` to `paths.session_log`):
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=plan phase_status=in_progress
   ```
3. Proceed immediately to Phase 3 (no approval gate)

## Phase 3 — Plan

Print banner: `── bf:feature | Plan ───────────────────────────────`

1. Dispatch `feature/plan/SKILL.md` as an Agent (model: opus) — it appends `## Plan` and `## Todo` blocks to `.bf/sessions/<build_timestamp>-<slug>-session-log.md`
2. If `skip_plan_gates` (from `state-ops.sh` read) is `true`: print one line, "Skipped the advisory plan gates (skip_plan_gates is on).", and go to step 3. Otherwise, after the plan agent completes, run both gates on the plan in parallel per the **Parallel Fan-Out** convention in `plugin-main.md` — named so they show on the fleet board, dispatched in one message, both awaited before you proceed (phase is still `plan` — both skills auto-detect plan advisory mode):
   - `complexity-gate`: dispatch `feature/complexity-gate/SKILL.md` as an Agent (model: opus)
   - `consistency-gate`: dispatch `feature/consistency-gate/SKILL.md` as an Agent (model: opus)
   Show findings from both to the user. Always proceed regardless of outcome — findings here are advisory only.
3. ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" \
     artifacts.plan="<build_timestamp>-<slug>-session-log.md" \
     artifacts.todo="<build_timestamp>-<slug>-session-log.md" \
     phase=execute phase_status=awaiting_approval
   ```
   - Ask the user: "I wrote the plan. Are you ready to start execution?"
   - If yes: `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase_status=in_progress` — proceed to Phase 4
   - If no: **Exit** (re-invoke `/bf:feature` when ready)

## Phase 4 — Execute

Print banner: `── bf:feature | Execute ───────────────────────────────`

1. Dispatch `feature/do-todo/SKILL.md` as an Agent (model: sonnet) — it loops internally until all items are checked
2. **Spot-check** before advancing state: compare the files, commits and counts the agent claims with `git diff --stat <base_ref>...HEAD` and `git log --oneline <base_ref>..HEAD`. A mismatch is a claimed file, commit or count that git does not show; extra history on a reused branch is not one. On a mismatch, re-dispatch do-todo for the gap or fix it yourself, then check again. If this was already the 3rd cycle: tell the user "Spot-check still fails after 3 cycles: <mismatches>. Check them manually." and stop.
3. When the spot-check passes:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=verify phase_status=in_progress
   ```
   Proceed immediately to Phase 4.5 (no approval gate)

## Phase 4.5 — Verify

Print banner: `── bf:feature | Verify ───────────────────────────────`

1. Dispatch `feature/verify/SKILL.md` as an Agent (model: sonnet)
   - Detects project type, consults conventions, determines test and lint commands
   - Runs full test suite (monorepo-scoped if applicable) — fixes failures caused by our changes; surfaces unrelated failures to the user
   - Runs linter with auto-fix where available — fixes all remaining issues manually if needed
2. When tests and lint are green:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=verify phase_status=in_progress
   ```
   Proceed immediately to Phase 4.75 (no approval gate)

## Phase 4.75 — Audit Stack

Print banner: `── bf:feature | Audit Stack ───────────────────────────────`

**Out-of-scope fixes (applies here and in Phase 5).** If a fix needs a file outside `changed_files`, or a path the spec or plan said not to touch, restate that in one line before dispatching the fix agent (see **Restate a wide effect** in `plugin-main.md`). Then append a `## Decisions` entry to `paths.session_log` recording the user's ruling (Block Writing Pattern, accumulate), and name the extra files in the fix prompt. A scope change recorded at the moment it is made is not later flagged by review-impl as an unexplained violation.

**Style-only auto-fix (applies to both "Should I fix these issues?" questions below and to Phase 5's "Should I fix these concerns?").** If `auto_fix_style` (from `state-ops.sh` read) is `true` and every finding to fix (blocked issues, review-impl concerns) is style-only — naming, formatting, comments, docstrings, layout, never behaviour or design — skip the question and treat the answer as yes. Any behaviour or design finding means ask as usual. Pushes still wait for the Phase 6 gate.

**Pending fixes (applies to every fix agent in this phase and in Phase 5).** Number the findings by position: `C<n>` = nth `- ` bullet under Blocked Issues in `## Complexity Report`, `K<n>` = nth `- ` bullet under BLOCK in `## Consistency Report`, `R<n>` = nth `- ` bullet under Concerns in `## Implementation Review`. Before dispatch, run `state-ops.sh pending_fixes=<chosen IDs, comma-separated> fix_base=$(git rev-parse HEAD)`. Add to the fix prompt: "Fix only these findings, in this order; this list overrides any instruction to fix every finding: <one line each: ID — `file:line`>. Before you start a finding, run `bash \"${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh\" fixing=<ID>`. After the fix, commit it alone (stage by path only the files you changed; `fix: <summary>`, with the issue or ticket prefix the `git` convention adds, and never the finding ID, which means nothing once the session ends), then run `bash \"${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh\" pending_fixes=<IDs still open> fix_base=$(git rev-parse HEAD) fixing=null` (`pending_fixes=null` when none). If you skip a finding or cannot fix it, run that same call without the ID before the next one, and say why in your report." The `fixing` key names the finding a commit past `fix_base` belongs to, which is how a resume tells what landed. When the agent returns, run `state-ops.sh pending_fixes=null fixing=null`.

**Recurring rules.** When a fix round resolves gate BLOCK findings, append one line per rule they broke to the `## Decisions` block of `paths.session_log` (Block Writing Pattern, accumulate): `- Recurring rule: <the rule, one line>`. Skip a rule already listed. do-todo's self-check reads these lines on later runs.

**Branch on `parallel_audit`** (read from build-state.json via `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh"` (no args) which prints the persisted `parallel_audit` from build-state.json — do NOT use `--read-config` here, which would re-read config.json and ignore the init-time snapshot):

### If `parallel_audit` is `false` (opt-out — sequential)

Read `${CLAUDE_PLUGIN_ROOT}/skills/feature/references/sequential-audit.md` and follow it, then continue at Phase 5.

### If `parallel_audit` is `true` (default — concurrent fan-out)

Run up to 3 scan → fix cycles, where each scan is a 3-way concurrent fan-out (2-way in **Team mode**, without `complexity-gate`):

1. **Record start timestamp:** `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" audit_started_at=$(date -u +%s)` — state survives across orchestrator turns.
2. **Empty the three report blocks** so a block from review-design or an earlier cycle cannot pass for this cycle's report, and a gate that dies reads as `NOT_FOUND`: `: | bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/write-block.sh" <paths.temp> --block "<header>"` for `## Complexity Report`, `## Consistency Report` and `## Implementation Review`.
   **Spawn three named Agents concurrently in a single tool-use block** per the **Parallel Fan-Out** convention in `plugin-main.md` (all model: opus). Name each so it shows on the fleet board:
   - `complexity-gate`: dispatch `feature/complexity-gate/SKILL.md` as an Agent
   - `consistency-gate`: dispatch `feature/consistency-gate/SKILL.md` as an Agent
   - `review-impl`: dispatch `feature/review-impl/SKILL.md` as an Agent
   IMPORTANT: all three must be in the SAME assistant message so they execute in parallel, and the fan-out is atomic — wait for all three to return before proceeding. Do not chain them, and do not have them message each other. Start the silent-agent watch from **Parallel Fan-Out** after the spawn.
3. **Record end timestamp:** after all three return, log the duration the clock reports — `echo "Audit stack wall-clock: $(( $(date -u +%s) - <audit_started_at> ))s (parallel)"`, reading `audit_started_at` from state.
4. Check all three reports:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/check-report-status.sh" "<paths.temp>" --block "## Complexity Report" --block "## Consistency Report" --block "## Implementation Review"`
5. Act on the `OVERALL:` line it prints (`PASS`, `ADVISORY`, `BLOCK` or `NOT_FOUND`). `NOT_FOUND` means a gate did not report, even when another gate blocks: the per-block lines name it. Re-run that gate once, then check again. If the report is still `NOT_FOUND` after the re-run, do not enter the `BLOCK` branch, which has nothing to fix: tell the user which gate produced no report and ask one question, re-run that gate again or proceed without its report. On proceed, record the missing gate in the session log.
6. If `PASS` or `ADVISORY`: show findings, then:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=finalize phase_status=in_progress
   ```
   Proceed to Phase 6.
7. If `BLOCK`:
   - Show blocked issues + review-impl concerns to the user.
   - Ask: "Should I fix these issues?"
   - If yes: record **Pending fixes**, then spawn ONE fix agent (model: sonnet) with prompt: "Read the `## Complexity Report`, `## Consistency Report` and `## Implementation Review` blocks with `bash \"${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/read-block.sh\" <paths.temp> --block \"## <name>\"` — one call per block. For each blocked issue and each review-impl concern, apply the prescribed fix. Stay within `changed_files`. Follow the `dev` convention. Apply the rules in `<prose path>` to code comments and to all prose you return." Then go back to step 1 (next cycle).
   - If no:
     ```
     bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=finalize phase_status=in_progress
     ```
     Proceed to Phase 6.
   - If 3rd cycle exhausted:
     ```
     bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=finalize phase_status=in_progress
     ```
     Log the duration the clock reports — `echo "Audit stack wall-clock: $(( $(date -u +%s) - <audit_started_at> ))s (parallel)"`, reading `audit_started_at` from state. Then tell the user "Max audit cycles reached. Review the remaining issues manually." and stop.

## Phase 5 — Review Implementation

> When `parallel_audit` is `true`, this phase is absorbed into Phase 4.75 (Audit Stack). See above.
>
> When `parallel_audit` is `false`, run the original sequential review-impl loop below.

Print banner: `── bf:feature | Review Implementation ───────────────────────────────`

Run up to 3 analyze → fix cycles:

1. Dispatch `feature/review-impl/SKILL.md` as an Agent (model: opus)
2. Run: `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/check-report-status.sh" "<paths.temp>" --block "## Implementation Review"`
3. If output is `PASS`: proceed to step 5
4. If output is `CONCERN`:
   - Show the concerns to the user
   - Ask: "Should I fix these concerns?" — unless **Style-only auto-fix** (Phase 4.75) answers yes
   - If yes: record **Pending fixes** (Phase 4.75), then dispatch `feature/review-impl/fix/SKILL.md` as an Agent (model: sonnet), applying the out-of-scope rule from Phase 4.75 first, then go back to step 1
   - If no (user accepts as-is): proceed to step 5
   - If this was already the 3rd cycle: log the duration the clock reports — `echo "Audit stack wall-clock: $(( $(date -u +%s) - <audit_started_at> ))s (sequential)"`, reading `audit_started_at` from state. Then tell the user "Max review cycles reached. Review the implementation manually." and stop
5. ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=finalize phase_status=in_progress
   ```
   **Record end timestamp:** log the duration the clock reports — `echo "Audit stack wall-clock: $(( $(date -u +%s) - <audit_started_at> ))s (sequential)"`, reading `audit_started_at` from state.
6. Proceed immediately to Phase 6 (no approval gate here — the combined gate is inside Phase 6)

## Phase 6 — Finalize

Print banner: `── bf:feature | Finalize ───────────────────────────────`

1. **Silent quality gate:** Before touching git, dispatch `feature/verify/SKILL.md` as an Agent (model: sonnet) one final time.
   - This catches any regressions introduced by review-impl fix cycles
   - If tests or lint fail: stop, tell the user which checks failed, and ask how to proceed — do **not** commit broken code
   - If all green: continue
2. **Pre-finalization gate** (`/bf:micro` Finalize step 2 points here; this step owns the question and the save rule). Run:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase_status=awaiting_approval
   ```
   Ask one question per turn. First: "Ready to finalize (commit, push, PR)? Reply `yes`, `commit only` to commit locally without a push or PR, or `no`."
   - If no: **Exit** (re-invoke the skill when ready).
   - If `commit only`: treat it as yes and save `commit_only=true`. A `yes` saves `commit_only=false`.
   - A session that shares the branch and does not own push and PR answers `commit only`.

   Then branch on `mode`:
   - **Full mode (`mode != "quick"`):** ask a second question: "Should I scan for TODO comments and collect them to the backlog after?" Save the answer as `collect_todos: true/false` so it survives session interruptions. Then run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase_status=in_progress collect_todos=<true|false> commit_only=<true|false>` and continue.
   - **Quick mode:** run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase_status=in_progress collect_todos=false commit_only=<true|false>` and continue. TODO scanning is always skipped in quick mode.
3. **ADR check:** apply the **ADR Awareness** convention from `plugin-main.md` against this session's changed files/decisions. Resolve and act on it before composing the commit.
4. **Compose commit message and PR content** (reasoning — model writes this):
   - **Commit message:** `feat:` prefix with a concise description. Include issue/ticket if enabled (e.g., `feat(#12): address review concerns`, `feat(PROJ-123): address review concerns`).
   - **PR title:** short, imperative (≤70 chars)
   - **PR body:** Read the `## Spec` block — `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/read-block.sh" <paths.session_log> --block "## Spec"` — and compose a short summary (2–3 sentences max) of what the feature does and why — no test descriptions, no minor change lists, no implementation details. Keep it for the next step.
   - **Coverage note:** when the change adds logic with more than one outcome, name which branches were actually executed during verify and which were only reasoned about. Cheap-to-drive paths and paths needing conditions that do not exist in the repo right now are not the same claim, and the undriven one is where the first real-use defect lands. A body that says "verified" without that split overstates coverage. Omit the note entirely when the change has no branching behaviour of its own.
5. **Run git finalize:**
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/finalize-git.sh" \
     --commit-msg "<commit message>" \
     --pr-title "<pr title>" \
     --pr-body-file <project_root>/.bf/tmp/pr-body.md \
     --baseline <paths.untracked_baseline> \
     [--commit-only]                          # only if state commit_only is true \
     [--add <path>]...                        # only on a rerun after exit 3 \
     [--leave-untracked]                      # only on a rerun after exit 3 \
     [--closes-issue <github_issue.number>]   # only if github_issue.enabled \
     [--jira-url <jira.ticket_url>]           # only if jira.enabled
   ```
   Write the PR body to `<project_root>/.bf/tmp/pr-body.md` with the Write tool first. Never put the body in the command: backticks in double quotes run as commands, and a body line that matches a heredoc terminator ends the heredoc.
   The script stages tracked edits, every untracked file made since the session started (anything not in `paths.untracked_baseline`), the `--add` files and `.bf/conventions/`. It commits if there are changes, pushes, creates the PR, and outputs the PR URL. When the branch already has an open PR, it keeps that PR's title and description, posts the body as a PR comment (once), and adds only a missing closing line for `--closes-issue` to the description.
   On exit 1, 3, 4, 5 or 6, read the header of `finalize-git.sh`, which owns each exit's meaning and recovery. Show the stderr, follow that recovery, then rerun. Under `/bf:autopilot`, rerun after exit 3 with `--leave-untracked`.
6. **If `jira.enabled` is `true` and state `commit_only` is not `true`:**
   - Invoke the `jira` skill: `transition-to(jira.ticket_key, "To Review")`
   - Invoke the `jira` skill: `add-comment(jira.ticket_key, "PR: <pr_url>")`
7. Tell the user: "The PR is open at <pr_url>. The build is complete." When state `commit_only` is `true`, say instead: "The change is committed locally. Nothing was pushed and no PR was opened." When a rerun used `--leave-untracked`, add one line naming the files left out of the commit.
8. ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=collect-todos phase_status=in_progress
   ```
9. If `collect_todos` is `true` (set at the pre-finalization gate): proceed to Phase 7. Otherwise: skip Phase 7, proceed directly to Phase 8 (Cleanup)

## Phase 7 — Collect TODOs (optional)

Print banner: `── bf:feature | Collect TODOs ───────────────────────────────`

1. Dispatch `feature/collect-todos/SKILL.md` as an Agent (model: sonnet)
2. The skill scans changes introduced by the feature branch for TODO comments, classifies them, and appends a `## Backlog` block to `.bf/sessions/<build_timestamp>-<slug>-session-log.md`
3. When complete:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" artifacts.backlog="<build_timestamp>-<slug>-session-log.md"
   # or if no items found:
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" artifacts.backlog=null
   ```
4. Proceed to Phase 8 (Cleanup)

## Phase 8 — Cleanup

Print banner: `── bf:feature | Cleanup ───────────────────────────────`

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/cleanup.sh"
```

Deletes the ephemeral temp file (`paths.temp`) and `build-state.json`. Persistent artifacts in `paths.session_log` (`spec`, `context`, `plan`, `todo`, `backlog`, `deployment`, `decisions`) are kept.

## State Updates

After every phase transition, use the helper script instead of reading/writing JSON manually:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=<phase> phase_status=<status>
```

The script auto-sets `updated_at`. Use dot notation for nested fields:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" artifacts.plan=20260409T14-dark-mode-session-log.md
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" collect_todos=true
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=execute phase_status=awaiting_approval
```

Multiple key=value pairs can be passed in a single call. Boolean values (`true`/`false`) and `null` are written as JSON primitives automatically.

## Error Recovery

- If the session ends mid-phase, the next `/bf:feature` invocation reads `.bf/sessions/build-state.json` and resumes
- If that state belongs to another run (`state_matches` is `false`), ask resume / archive / abort per On Invocation step 2 instead of resuming
- If any sub-agent dies mid-run on a transient error (network, auth, no return): do not reset or restore files yourself, because `git status` cannot tell a half-applied edit from finished work or the user's own changes. Re-spawn it once with only what is left (a fix agent gets only the IDs still in `pending_fixes`. An agent can die between its commit and the state update. When `git rev-list <fix_base>..HEAD` is not empty and `fixing` is set, drop the `fixing` ID: that commit is its fix. When commits lie past `fix_base` and `fixing` is null, the state predates this rule and its fix commits carry the ID as `fix: <ID> <summary>`: drop each pending ID that a commit subject past `fix_base` names. Save the shorter list with `state-ops.sh pending_fixes=<rest> fix_base=$(git rev-parse HEAD) fixing=null` before the re-spawn, so a second death resumes from it. A fan-out re-spawns only the agents that did not return), and add to its prompt: "A previous attempt died mid-run. Run `git diff HEAD` first. It may hold a half-applied edit for <the `fixing` ID when no commit landed, else the first ID left> (for verify: leftover mutations from its runner). Finish or revert only that, and leave every other uncommitted change alone." If the retry also fails, stop and tell the user
- If the branch `feat/<slug>` already exists, switch to it instead of creating a new one
- If state shows phase `done`, tell the user the build is already complete

Here is the idea:
$ARGUMENTS
