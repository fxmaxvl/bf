# POC run

A POC run (`board.sh init --kind poc`) builds a proof of concept with the team. It follows
`${CLAUDE_PLUGIN_ROOT}/skills/poc/SKILL.md` for the shape of the POC, and the team phases for the
work. Its hard rule holds for the whole run. No git: no branches, no worktrees, no commits, no PR.
Reading repo state is fine. Where this file and the team phases differ, this file wins.

## Phase 1: Understand

Run inline, one question per turn, steps 2 to 4 of bf:poc's On Invocation section and its Phase 1
section (interview and brainstorm). They fix the location (`./poc/<slug>/` or `~/.bf/pocs/<slug>/`) through
`poc-paths.sh`, and write `BRIEF.md`. Then run its Phase 2 section (brief check). Record `poc_dir` and
`brief_path` under `## Brainstorm` in the run's `brief`. `BRIEF.md` is the POC's own record, and the
run's `brief` points at it.

## Phase 2: Definition of done

Propose this default, and ask one question to accept or edit it:
1. All planned tasks are accepted.
2. The smoke run passes end to end and shows the brief's "Proof of success".
3. The sync check finds no drift between the code and `BRIEF.md`.
4. "How to run" in `BRIEF.md` holds the exact commands.

## Phase 3: Plan

Split the core flow into components. Each `poc` task owns one subfolder of `poc_dir`. Tasks that
share files go in sequence, through `--deps`. A task may also be `research`. There are no `micro`,
`quick` or `bug-fix` tasks, because they commit.

## Phase 4: Run the team

- **Dispatch:** no `board.sh branch`, and no `isolation`. Fill the developer brief with mode `poc`.
  The poc block replaces its Branch and Run the skill sections. Name the task's subfolder as the
  developer's only write area.
- **ADR entries:** developers propose ADR entries and shortcuts in their reports. Only the lead writes
  `BRIEF.md`, so parallel developers never edit it at the same time. Add each accepted entry when you
  accept the task.
- **Review:** read the subfolder's files and the developer's smoke output, not a git diff.
- **Accept:** `board.sh set <id> status=done`, then stop the agent. Nothing is merged.

## Phase 5: Definition of done

1. Run the smoke run from bf:poc's Phase 4 section yourself. Do not fix what fails.
   Each failure becomes a `poc` task for the developer who owns that part.
2. Run the sync check from its Phase 5 section. Fix drift in `BRIEF.md` yourself.
   Drift in the code turns into a task.
3. End with the summary from bf:poc's Wrap-up section, in place of the team report's PR line.

## Retrospective

The retrospective runs unchanged. `gh issue` posts to fxmaxvl/bf and touches no git state in the
POC, so the no-git rule allows it.
