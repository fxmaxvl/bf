# POC run

A POC run (`board.sh init --kind poc`) builds a proof of concept with the team. It follows
`${CLAUDE_PLUGIN_ROOT}/skills/poc/SKILL.md` for the shape of the POC, and the team phases for the
work. Its hard rule holds for the whole run. No git: no branches, no worktrees, no commits, no PR.
Reading repo state is fine. Where this file and the team phases differ, this file wins.

The steps to record in a poc run are `Goal and done list`, `Plan`, `Smoke run` and `Retrospective`. Record each with `board.sh step`, as the **Live page** paragraph of `lead.md` says.

## Phase 1: Interview

Run inline, one question per turn, steps 2 to 4 of bf:poc's On Invocation section and its Phase 1
section (the interview). This is the product-owner interview of team Phase 1 (Interview). Ask the
user the product items: the hypothesis, the proof of success, the core flow, and the scope and
constraints. The lead decides the stack, the real versus faked parts and the approach itself. It
records each decision as an ADR entry in `BRIEF.md`. This replaces bf:poc's "the user picks". The
steps fix the location (`./poc/<slug>/` or `~/.bf/pocs/<slug>/`) through `poc-paths.sh`, and write
`BRIEF.md`. Then run its Phase 2 section (brief check). Record `poc_dir` and `brief_path` under
`## Brainstorm` in the run's `brief`. `BRIEF.md` is the POC's own record, and the run's `brief`
points at it. The plan-gate line comes from team On Invocation step 5 (resume or init).

A product manager or a researcher can join before the playback, and QA before code (`qa-cases`)
works, as in the team phases. Write the accepted rules to `BRIEF.md`.

## Phase 2: Playback and definition of done

Run one playback gate. Play back the hypothesis, the scope, the lead's stack and real-versus-faked
choices, and the DoD below. Ask one question: approve, or correct. The default DoD items stay:
1. All planned tasks are accepted.
2. The smoke run passes end to end and shows the brief's "Proof of success".
3. The sync check finds no drift between the code and `BRIEF.md`.
4. "How to run" in `BRIEF.md` holds the exact commands.

## Phase 3: Plan

The plan belongs to the lead, as in team Phase 3 (Plan): the lead registers the tasks without a
question, and asks for approval only when the plan-gate line in `brief` is on. Split the core flow
into components. Each `poc` task owns one subfolder of `poc_dir`. Tasks that share files go in
sequence, through `--deps`. A POC has no git and no rebase backstop, so the parallel same-file rule
of team Phase 3 does not apply. A task may also be `research`, `product` or `qa`. There are no
`micro`, `quick` or `bug-fix` tasks, because they commit. When QA after merge joined,
add `qa-check1` with `--deps` on the `poc` tasks in its scope.

## Phase 4: Run the team

- **Dispatch:** no `board.sh branch`, and no `isolation`. Fill the developer brief for `poc` tasks
  only. The poc block replaces its Branch and Run the skill sections. Name the task's subfolder as
  the developer's only write area. A role follows `role-briefs.md` from dispatch to accept. Its
  comparison with `<id>.before` ignores `poc_dir`, because you and the developers write there.
- **ADR entries:** developers propose ADR entries and shortcuts in their reports. Only the lead writes
  `BRIEF.md`, so parallel developers never edit it at the same time. Add each accepted entry when you
  accept the task.
- **Review:** read every file of the subfolder to its last line, and the developer's smoke output, not a git diff.
  For each fake of a real service or data source, list what the fake assumes about the real one: fields
  it echoes, formats, errors, order, limits. Check each item against the real source, its docs or a real
  reply, because a smoke run against the fake cannot prove it. A wrong assumption is a rework finding.
  Write one that you cannot check to `BRIEF.md` as a shortcut, and name it in the final summary.
- **Accept:** for a `poc` task, `board.sh set <id> status=done`, then stop the agent. Nothing is merged.
- **QA check:** it waits until your smoke run (Phase 5, step 1) passes on the current files. When
  `board.sh ready` returns nothing except waiting QA checks and nothing is running, do the smoke run.
  A failure becomes a `poc` task. On a pass, dispatch the check. The loop ends when `ready` is empty
  and nothing is running. There is no complexity pass. After a resume, or after another task is
  accepted, do the smoke run again before a check starts.
  - Before the spawn, copy `poc_dir` to `<run_dir>/qa/<id>/`. Give QA `brief_path` and the
    "How to run" commands. In the brief, the repo line holds the path of the copy and no commit, and
    the report has `Commit: none`. When the copy cannot run, QA reports the items as `blocked` and never
    uses the original.
  - Write the file list and checksums of `poc_dir` to `<run_dir>/qa/<id>.sums` before the check, and
    compare them at review. A difference that you did not make is a breach, and follows the edge case
    for edits outside a worktree. For a re-spawn, compare first, then copy to a new
    folder such as `<run_dir>/qa/<id>-2/`, because a copy into the old folder mixes old and new files.
  - Run the copy and the checksums through `bash -c`, because `allowed-tools` lists no copy command.
  - The git commands of the QA check do not apply. The copy stays in the run folder, so skip its
    removal in the Report step. A fix task goes to the owner of the subfolder.

## Phase 5: Definition of done

1. Run the smoke run from bf:poc's Phase 4 section yourself. Do not fix what fails.
   Each failure becomes a `poc` task for the developer who owns that part. When no task was
   accepted since the last pass of the smoke run, use that pass.
2. Run the sync check from its Phase 5 section. Fix drift in `BRIEF.md` yourself.
   Drift in the code turns into a task.
3. End with the summary from bf:poc's Wrap-up section, in place of the team report's PR line.

## Retrospective

The retrospective runs unchanged. `gh issue` posts to fxmaxvl/bf and touches no git state in the
POC, so the no-git rule allows it.
