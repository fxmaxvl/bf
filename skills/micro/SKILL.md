---
name: micro
description: Micro workflow for small, focused refactors — clarifies only if needed, then executes directly with complexity and quality guards. Under bf:team (`--team`), the consistency gate replaces the complexity gate, because the lead runs complexity once per repo. With `--team --rework`, micro runs one review cycle on the rework diff only (see Rework mode).
argument-hint: [--team] [--rework] [refactoring description]
allowed-tools: Read, Write, Grep, Glob, Agent, Bash(git *), Bash(gh *), Bash(bash *), Bash(mktemp *), mcp__*__jira__*
model: opus
disable-model-invocation: false
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first — it contains plugin-wide rules that apply to this skill.

Orchestrate a minimal refactoring workflow. No brainstorm, no plan file, no approval gate before code. Clarify only if the instruction is ambiguous, then execute directly.

## Sub-skill Resolution

Sub-skill SKILL.md files are bundled with the plugin. Prepend `${CLAUDE_PLUGIN_ROOT}/skills/` to the path column to get the absolute path.

**Invocation patterns:** follow **Sub-skill Invocation** in `plugin-main.md`.

| Sub-skill | SKILL.md path | Invocation | Model |
|-----------|---------------|------------|-------|
| execute | `micro/execute/SKILL.md` | Agent | sonnet |
| verify | `feature/verify/SKILL.md` | Agent | sonnet |
| complexity-gate | `feature/complexity-gate/SKILL.md` | Agent | opus |
| review-impl | `feature/review-impl/SKILL.md` | Agent | opus |
| review-impl/fix | `feature/review-impl/fix/SKILL.md` | Agent | sonnet |

**Target-repo prompt.** When `## Target Repos` is non-empty, add to every verify, complexity-gate, review-impl and fix agent prompt its lines, the `## Changed Paths` lines, and: "The change lives in these checkouts, not the session repo. Run `state-ops.sh`, `read-block.sh` and report writes from the session repo. Per checkout, run `changed-packages.sh` and `detect-stack.sh` with the checkout as cwd (`cd <checkout> && bash <script>`); their `changed_files` supersede `## Changed Paths`. A checkout has no session baseline, so `changed_files` also lists untracked files that existed before the session. Keep only the ones this change made. Run tests, lint and fixes there, use `git -C <checkout>` and absolute paths for every git command and file read or edit, and commit only there. Never edit or commit in the session repo."

## Status Banners

At the start of every phase, print a banner:

```
── bf:micro | Name ───────────────────────────────
```

Print as plain text (not in a code block).

## Phase Flow

```
init → [clarify if needed] → execute → verify → [complexity guard (consistency under --team) → review-impl ⇄ fix, skipped for non-code changes] → verify (silent) → [GATE: ready?] finalize → cleanup
```

Rework path (`--team --rework`, see Rework mode): init → [clarify if needed] → execute → verify → one review-impl cycle, one fix pass → verify (silent) → [GATE: ready?] finalize → cleanup (skipped under bf:team).

## On Invocation

Write `$ARGUMENTS` to `<working directory>/.bf/tmp/micro-args.txt` with the Write tool (see **Script Input** in `plugin-main.md`), then probe the arguments and git state in one call:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/init-probe.sh" < "<working directory>/.bf/tmp/micro-args.txt"
```

Keep its JSON for Phase 0. Micro reads `project_root`, `has_state`, `team`, `rework`, `archive_done`, `gh_issue`, `jira_key`, `jira_url`, `idea`, `current_branch`, `main_branch` and `is_main`. It ignores `quick` and `state_matches`, which describe feature runs, and `base_ref`, because micro never diffs against the base branch.

If `has_state` is `true` and the probe's `archive_done` is `true`, the state belongs to a finished run. Under bf:team, micro skips cleanup, so every finished team run leaves a done state. Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" --archive`, then start from Phase 0. An interrupted run keeps its resume.

If `has_state` is `true` and `archive_done` is `false`:
- Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh"` to load state
- If `phase_status` is `"awaiting_approval"` and `phase` is `"finalize"`: ask the finalize gate question again (Finalize step 2), and save its answer the same way.
- If `phase_status` is `"awaiting_approval"` in any other phase: ask "Paused before [current phase]. Ready to proceed?" If yes, set `phase_status=in_progress` and continue. If no, exit.
- Otherwise: resume the current phase

If `has_state` is `false`, or after the archive above: start from Phase 0.

## Phase 0 — Init

Print banner: `── bf:micro | Init ───────────────────────────────`

Use the `init-probe.sh` output from On Invocation (do **not** re-run it).

1. **GitHub issue**: if `gh_issue` is not null: set `github_issue.enabled=true`, use `gh-<gh_issue>-<short-description>` as slug.
2. **Jira ticket**: if `jira_key` is not null (the probe detects only Atlassian Cloud URLs, `https://<site>.atlassian.net/browse/<KEY>`. Any other Jira link stays in `idea`): invoke the `jira` skill to verify MCP tools are available (stop if not), transition to "In Progress", use `<jira_key>-<short-description>` as slug.
3. If neither: derive a short kebab-case slug from `idea` (e.g., "split processOrder method" → "split-process-order").
4. **Branch selection**:
   - If `is_main` is `true`: create and checkout `feat/<slug>`.
   - If `is_main` is `false`: ask "You're on `<current_branch>`. Continue here or create a new branch `feat/<slug>` from `<main_branch>`?" — act on the answer.
   - **Targets in other repos** (files to change live outside the session repo): skip both bullets above. The session repo stays untouched. Run `mktemp -d` once and record the printed path. Use that literal path as `<scratch>` in every Bash call, because shell variables do not carry across calls. Then run this for each target repo, with `<source>` set when a local checkout exists:
     ```bash
     bash "${CLAUDE_PLUGIN_ROOT}/skills/micro/scripts/target-worktree.sh" --scratch "<scratch>" <owner/repo> <slug> [<source>]
     ```
     The script fetches, sets `origin/HEAD`, and picks `feat/<slug>` or the first free `feat/<slug>-<n>` without losing unpushed work. With no `<source>` it clones with `gh`. It prints one `<owner/repo> <checkout> <branch> [<source>]` line. On a non-zero exit, stop and show its message. After step 5, write the printed lines as a `## Target Repos` block to `paths.session_log`. Later phases and resumes read it with `read-block.sh`.
     **Continuing in an existing checkout.** When the instruction names a target checkout and branch to continue in (a bf:team rework or re-spawn gives them), do not make a new one: a new checkout starts from `origin/HEAD` and loses the commits of the earlier round. Run the script in reuse mode instead, once per such repo:
     ```bash
     bash "${CLAUDE_PLUGIN_ROOT}/skills/micro/scripts/target-worktree.sh" --reuse "<checkout>" <owner/repo> [<source>]
     ```
     It creates nothing and prints the same line, with the branch the checkout is on. Use that line in `## Target Repos`. After step 5, also add one line per reused checkout to `## Decisions` of `paths.session_log`, the same way as `## Target Repos`: `- Reused checkout: <checkout>`. Phase 1 and Phase 7 never remove a reused checkout, because it may hold the only copy of the commits.
5. Initialize state:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" --init \
     --slug "<slug>" \
     --idea "<idea>" \
     --mode micro \
     [--jira-key PROJ-123 --jira-url <url>] \
     [--gh-issue 42]
   ```
6. Override initial phase:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=clarify phase_status=in_progress
   ```
   When the probe's `team` is true, add `team=true` to that call. A resume has no arguments, so
   Phase 4 reads `team` from state, never from `$ARGUMENTS`.

   Rework mode (see the Rework mode section): when `team` and `rework` are both true and `## Target Repos` is empty, run `git rev-parse HEAD` in its own call. Add `rework_base=<literal sha>` to the call above. Then append the Rework mode line to `## Decisions`.
7. Write the instruction to `paths.qa` under the `## QA` block header — that is the header
   review-impl, its fix pass, and the Phase 6 PR body all read:
   ```markdown
   # Micro Instruction

   ## QA
   <idea from $ARGUMENTS>
   ```
8. Proceed to Phase 1.

## Rework mode

A bf:team developer runs `/bf:micro --team --rework` for a light rework: the lead found only small issues in finished work. Micro reviews the rework diff once and skips the consistency guard.

- **Trigger.** The probe's `team` and `rework` are both true, and `## Target Repos` is empty. `--rework` without `--team` runs the normal flow. In a Target Repos run, HEAD of the session repo is not a rework base. Micro takes the full flow there, in the recorded checkout that Phase 0 reuses (`target-worktree.sh --reuse`), never in a new one.
- **State.** Phase 0 (step 6, Override initial phase) saves `rework_base`, the HEAD sha before the rework edits. A non-null `rework_base` in state means rework mode. Later phases read it from state, because a resume has no arguments. Phase 0 also appends one line to `## Decisions` of `paths.session_log` (Block Writing Pattern, accumulate): `- Rework mode: consistency guard skipped, one review-impl cycle on git diff <sha>, one fix pass.` Write it only when `rework_base` is saved. The lead's phase check reads it. It stands in for the `Team mode:` line, which Phase 4 writes.
- **Phase 3 (Verify).** After green, skip the rest of Phase 4, the non-code change check included, and run only Phase 4 step 5 (Set the review-impl phase). Write no `Team mode:` line.
- **Phase 5 (Review Implementation).** Run one cycle, with the checks and prompts in Phase 5.
- **Phase 6 and Phase 7** run unchanged.

## Phase 1 — Clarify

Print banner: `── bf:micro | Clarify ───────────────────────────────`

**Missing targets.** When the instruction targets the same file in several repos, check it exists in each `## Target Repos` checkout. If it is missing in some, list those repos and ask one question: create the file there, skip those repos, or handle them separately in another run. On skip or separate, remove those checkouts (with a `<source>`: `worktree remove` and `branch -D` as in Phase 7; else `rm -rf <checkout>`) and drop their lines from `## Target Repos`. A checkout with a `- Reused checkout:` line in `## Decisions` is never removed: it may hold the only copy of the commits. Drop only its line from `## Target Repos`. Ask any ambiguity question below only after this one is answered.

If the instruction is clear and unambiguous → do **not** ask anything. Go straight to the phase call below.

If anything is ambiguous: ask ONE clarifying question (the single most important gap). Wait for the answer. If the instruction changed meaningfully, update `paths.qa` with the refined task. Then run the phase call, as in the clear case:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=execute phase_status=in_progress
```

Proceed to Phase 2.

## Phase 2 — Execute

Print banner: `── bf:micro | Execute ───────────────────────────────`

Dispatch `micro/execute/SKILL.md` as an Agent (model: sonnet). If `## Target Repos` is non-empty, paste its lines into the prompt.

When it completes, run the script below. It writes the `## Changed Paths` block for a `## Target Repos` run and writes nothing for a single-repo run. The header of the script defines the block format. It also prints a `docs_only=` line. Ignore that line here. Phase 4 runs the script again and reads `docs_only=` from that run.
```
bash "${CLAUDE_PLUGIN_ROOT}/skills/micro/scripts/changed-paths.sh" "<paths.session_log>"
```
Then:
```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=verify phase_status=in_progress
```

Proceed immediately to Phase 3 (no approval gate).

## Phase 3 — Verify

Print banner: `── bf:micro | Verify ───────────────────────────────`

Dispatch `feature/verify/SKILL.md` as an Agent (model: sonnet), with the **Target-repo prompt** when it applies (as for every gate and fix agent in Phases 4–6).
- Runs tests and lint, auto-fixes where possible.
- Surfaces unrelated failures to the user.

When tests and lint are green: proceed immediately to Phase 4. **Do not update `phase` — leave it as `verify`.** The complexity gate reads `phase=verify` to trigger scan mode. In Rework mode, Phase 4 runs only step 5 (Set the review-impl phase): follow Rework mode, Phase 3 (Verify).

## Phase 4 — Complexity Guard

Print banner: `── bf:micro | Complexity Guard ───────────────────────────────`, or `Consistency Guard` in **Team mode** (below).

**Non-code change check.** Both this phase and Phase 5 spawn opus agents to reason about
new code. When the task produced none, they cost two round-trips and find nothing.

Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/micro/scripts/changed-paths.sh" "<paths.session_log>"` and read its `docs_only=` line. The record covers committed work only. If it prints `docs_only=true` and `git -C <checkout> status --short` is empty in every `## Target Repos` checkout, skip. Otherwise run the check from inside each repo that holds the change: the session repo, or each `## Target Repos` checkout when that block is non-empty. A single-repo run always prints `docs_only=false`, so it takes this path:

```bash
cd <repo> && bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/rename-only.sh"
```

It prints `skip: true` when every changed entry is a pure rename (`R100`) or a modification whose added and removed lines differ only inside quoted path or module literals (single- or double-quoted, no whitespace, `$`, backtick or parenthesis, with a `/` or a dotted name), paired line by line inside each hunk and read from the working tree, so uncommitted edits count, and `skip: false` for anything else. Skip this phase and Phase 5 — go straight to Phase 6 — only when every repo prints `skip: true`. On any `skip: false`, both gates run as normal.

If skipping, record it and say so:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=finalize phase_status=in_progress
```

Tell the user which gates were skipped and which check licensed it, then proceed to Phase 6.

**Team mode.** When `team` (from the `state-ops.sh` read) is true, a bf:team developer runs this
micro. The lead runs the complexity gate once per repo, after all of that repo's tasks merge. Run
the cycles below with `feature/consistency-gate/SKILL.md` in place of the complexity gate, named
`consistency-gate`. Read `## Consistency Report` wherever the steps name `## Complexity Report`,
and its `BLOCK` section wherever they name Blocked Issues. Say "consistency issues" in the step 4
question. Before the first cycle, append this line to the `## Decisions` block of
`paths.session_log` (Block Writing Pattern, accumulate):
`- Team mode: consistency-gate ran in place of complexity-gate.` The lead's phase check reads it.

When the phase is not skipped, run up to 3 scan → fix cycles:

1. Dispatch `feature/complexity-gate/SKILL.md` as an Agent (model: opus).
   Phase is `verify` — the skill auto-detects scan mode and scans `changed_files`.
2. Run: `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/check-report-status.sh" "<paths.temp>" --block "## Complexity Report"`
3. If output is `PASS` or `ADVISORY`: show findings if any, proceed to step 5.
4. If output is `BLOCK`:
   - Show the blocked issues to the user.
   - Ask: "Should I fix these complexity issues?"
   - If yes: spawn a fix agent (model: sonnet) with this prompt:
     "Read the `## Complexity Report` block with `bash \"${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/read-block.sh\" <paths.temp> --block \"## Complexity Report\"`. For each issue under Blocked Issues, apply the prescribed fix. Do not modify any file outside `changed_files`. Follow the `dev` convention (resolved via the lookup in `plugin-main.md`). Apply the rules in `<prose path>` to code comments and to all prose you return."
     Then go back to step 1.
   - If no (user accepts as-is): proceed to step 5.
   - If this was already the 3rd cycle: tell the user "Max complexity fix cycles reached. Review the blocked issues manually." and stop.
5. ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=review-impl phase_status=in_progress
   ```
6. Proceed immediately to Phase 5 (no approval gate).

## Phase 5 — Review Implementation

Print banner: `── bf:micro | Review Implementation ───────────────────────────────`

**Rework mode.** When state `rework_base` is not null, follow this block with the cycle steps below. Outside Rework mode, skip this block.

- First run `git merge-base --is-ancestor <rework_base> HEAD`. If it fails, the sha is gone or off this branch. Run `state-ops.sh rework_base=null phase=verify phase_status=in_progress`, append one line to `## Decisions` (`- Rework mode dropped: <sha> is not an ancestor of HEAD, full flow taken.`), and go back to Phase 4 (Complexity Guard) for the full flow.
- Add this to the review-impl prompt and to the fix prompt: "Review the changes in `git diff <rework_base>` and in the untracked files from `git ls-files --others --exclude-standard -- . ':!.bf'`. This scope supersedes `changed_files`. You may read the surrounding code, and report a regression that these lines cause elsewhere. Do not raise concerns about code these lines do not affect."
- Add this to the fix prompt: "Report each concern you did not fix, with the reason."
- Run one cycle only. On CONCERN, ask the fix question as in step 4 (the CONCERN branch) and dispatch the fix agent at most once. Then go to step 5 (Set the finalize phase), with no second review and no 3rd-cycle message. List the concerns the fix pass left under `## Decisions`.

Run the cycle steps below. Outside Rework mode, run up to 3 analyze → fix cycles:

1. Dispatch `feature/review-impl/SKILL.md` as an Agent (model: opus).
2. Run: `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/check-report-status.sh" "<paths.temp>" --block "## Implementation Review"`
3. If output is `PASS`: proceed to step 5.
4. If output is `CONCERN`:
   - Show the concerns to the user.
   - Ask: "Should I fix these concerns?"
   - If yes: dispatch `feature/review-impl/fix/SKILL.md` as an Agent (model: sonnet), then go back to step 1.
   - If no (user accepts as-is): proceed to step 5.
   - If this was already the 3rd cycle: tell the user "Max review cycles reached. Review the changes manually." and stop.
5. ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=finalize phase_status=in_progress
   ```
6. Proceed immediately to Phase 6 (no approval gate here — the gate is inside Phase 6).

## Phase 6 — Finalize

Print banner: `── bf:micro | Finalize ───────────────────────────────`

1. **Silent quality gate**: dispatch `feature/verify/SKILL.md` as an Agent (model: sonnet).
   - Catches regressions introduced by review-impl fix cycles.
   - If tests or lint fail: stop, tell the user which checks failed, ask how to proceed — do **not** commit broken code.
   - If green: continue.
2. **Pre-finalization gate**:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase_status=awaiting_approval
   ```
   Ask the gate question and save its answer as `skills/feature/SKILL.md` Phase 6 step 2 defines (the three replies, the `commit_only` save). Micro has no TODO question: save `phase_status=in_progress commit_only=<true|false>` and continue.
3. **ADR check:** apply the **ADR Awareness** convention from `plugin-main.md` against this session's changed files/decisions. Resolve and act on it before committing.
4. **Compose commit message and PR content** (reasoning — model writes this), following the `git` convention (resolved via the lookup in `plugin-main.md`):
   - **Commit message**: `refactor:` prefix with a concise description. If `github_issue.enabled`, include the issue number (e.g., `refactor(#12): split processOrder into smaller methods`); if `jira.enabled`, include the ticket key.
   - **PR title**: short, imperative (≤70 chars).
   - **PR body**: Micro mode produces no spec — read the `## QA` block with `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/read-block.sh" <paths.temp> --block "## QA"` and derive a 2–3 sentence summary describing what was refactored and why.
   - **Coverage note**: when the change adds logic with more than one outcome, name which branches were actually executed during verify and which were only reasoned about. Cheap-to-drive paths and paths needing conditions that do not exist in the repo right now are not the same claim, and the undriven one is where the first real-use defect lands. A body that says "verified" without that split overstates coverage. Omit the note entirely when the change has no branching behaviour of its own.
5. **Run git finalize:**
   **Target repos first:** if `## Target Repos` is non-empty and state `commit_only` is `true`, run no push, no `gh pr create` and no `finalize-git.sh`. The commits stay in the checkouts. Go to step 6.
   If `## Target Repos` is non-empty and `commit_only` is not `true`, skip `finalize-git.sh` (in the session repo it could push to main). Instead, per line: `git -C <checkout> push -u origin <branch>`, then `gh pr create -R <owner/repo> --head <branch> --title "<pr title>" --body-file <project_root>/.bf/tmp/pr-body.md`. Write that file with the Write tool first, one body per repo. Never put the body in the command: backticks in double quotes run as commands, and a body line that matches a heredoc terminator ends the heredoc. If `github_issue.enabled`, end each body with `Closes <session>#<number>` when there is one target repo, else `Refs <session>#<number>` (`<session>` from `gh repo view --json nameWithOwner -q .nameWithOwner` in the session repo). GitHub closes it when that PR merges into its default branch; with several PRs, the first merge would close it early. Collect every PR URL. With several, also run `gh issue comment <number> -R <session> --body-file -` listing the URLs and saying to close the issue after the last one merges. Go to step 6.
   Otherwise write the PR body to `<project_root>/.bf/tmp/pr-body.md` with the Write tool, then run:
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
   The script stages tracked edits, every untracked file made since the session started (anything not in `paths.untracked_baseline`), the `--add` files and `.bf/conventions/`. It commits if there are changes, pushes, creates the PR, and outputs the PR URL. When the branch already has an open PR, it keeps that PR's title and description, posts the body as a PR comment (once), and adds only a missing closing line for `--closes-issue` to the description.
   On exit 1, 3, 4, 5 or 6, read the header of `finalize-git.sh`, which owns each exit's meaning and recovery. Show the stderr, follow that recovery, then rerun. Under `/bf:autopilot`, rerun after exit 3 with `--leave-untracked`.
6. If `jira.enabled` and state `commit_only` is not `true`:
   - Invoke the `jira` skill: `transition-to(jira.ticket_key, "To Review")`
   - Invoke the `jira` skill: `add-comment(jira.ticket_key, "PR: <pr_url>")`
7. Tell the user: "PR is up at <pr_url>. Build complete!" For target repos, list one PR URL per repo. When state `commit_only` is `true`, say instead: "The change is committed locally. Nothing was pushed and no PR was opened." When a rerun used `--leave-untracked`, add one line naming the files left out of the commit.
8. ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=done phase_status=in_progress
   ```
9. Proceed to Phase 7.

## Phase 7 — Cleanup

Print banner: `── bf:micro | Cleanup ───────────────────────────────`

A checkout with a `- Reused checkout:` line in `## Decisions` is never removed, whatever `commit_only` holds: skip it in the removal below, and tell the user its path and branch.

When state `commit_only` is `true` and `## Target Repos` is non-empty, nothing was pushed. The checkouts hold the only copy of the commits. Skip the removal below. Keep every checkout, branch and the scratch dir, and tell the user each checkout path and branch. Then run `cleanup.sh`.

Otherwise, for each `## Target Repos` line with a `<source>`, first run `git -C <source> worktree remove <checkout>`. If it refuses (modified or untracked files), show `git -C <checkout> status --short` and ask one question: discard them (rerun with `--force`) or keep the checkout. Once removed, `git -C <source> branch -D <branch>` (the pushed PR branch keeps the commits). When no checkout was kept, `rm -rf <scratch>` (the parent dir of the checkouts; this also removes the clones); otherwise tell the user the kept paths. Then:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/cleanup.sh"
```

## State Updates

After every phase transition:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" phase=<phase> phase_status=<status>
```

Multiple key=value pairs can be passed in a single call.

## Error Recovery

- If session ends mid-phase, the next `/bf:micro` invocation reads `build-state.json` and resumes.
- If branch `feat/<slug>` already exists in the session repo, switch to it. In a target repo, Phase 0 handles it.
- If state shows phase `done` and the probe's `archive_done` is not `true` (see On Invocation), tell the user the build is already complete.

Here is the instruction:
$ARGUMENTS
