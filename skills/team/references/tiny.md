# Size tiny

The whole change fits in one message. This session does the work itself, with one reviewer and one
question to the user. Create no board, brief, build state, session log or worktree. When the work ends,
follow **Solo** step 5 in the front door.

Go to **Step up** in the front door, and keep the edits, as soon as one of these is true: the change no
longer fits in one message, the cause is not what it seemed, the fix after the review would be larger
than the change itself, or the work needs a new decision about behavior.

## 1. Look

1. Run `git status --short` before any edit. Note each file with the user's own changes (untracked
   files too) that the change will touch.
2. Resolve the conventions, then read `dev` in full:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/scan-conventions/scripts/resolve-conventions.sh" dev testing git code-review prose`.
3. Find the test and lint commands: `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/detect-stack.sh"`.
   If it finds none, use the command that the repo docs or test files show.
4. Read the code that the change touches, and the tests for that code.

## 2. Edit

For a fix, write the failing test first and see it fail. With no test command, reproduce the bug by hand
before and after, and say so in step 5. Keep the edit to the request. If it changes behavior and the
repo has tests for that code, add or update one.

## 3. Test

Run the nearest tests and the lint, with the commands from step 1. Fix what the change broke. If no
command exists, say "no test command found" in step 5 and do not claim that tests passed.

## 4. Review

Start exactly one fresh reviewer with the `Agent` tool and `model: sonnet`. Give it the request, the
paths of the `dev`, `testing`, `code-review` and `prose` conventions, and the diff of the changed paths:
`git diff HEAD -- <paths>`, plus `git diff --no-index -- /dev/null <file>` for each new file (exit 1 is no
error). It reports problems only, edits nothing, and applies the `prose` rules to all prose. Fix the real
findings once, then run the tests again. Start no second review.

## 5. Ask

Show the points below, then ask one question with three choices: commit only, commit and open a PR,
or leave the change uncommitted. If the request gave the choice, skip the question. One exception: when
that choice is a commit or a PR and a changed file held the user's own changes (step 1), ask only whether
the commit may include them. On "no", leave the change uncommitted.

- The diff summary (`git diff HEAD --stat -- <paths>`, plus the new files), and the test result, the
  by-hand reproduction, or "no test command found".
- Each finding that you did not fix, and each changed file with the user's own changes (step 1).
  A commit takes the whole file, so it includes them.

## 6. Commit

Skip this step if the user chose to leave the change uncommitted.

1. Find the default branch with `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/changed-packages.sh" --print-base`
   (drop the `origin/` prefix). On it, run `git checkout -b feat/<slug>`, or
   `fix/<slug>` when the `git` convention says so. Uncommitted changes come along. Never commit on the
   default branch.
2. Stage only the files of this change: `git add -- <paths>`. Commit with `git commit -m "<msg>" -- <paths>`
   and the prefix that the `git` convention gives. The user's other changes stay out.
3. If the user chose a PR, write the body to `<working directory>/.bf/tmp/pr-body.md` with the Write
   tool. Print one line: "this pushes `<n>` commits on `<branch>` and opens a PR", or "... and updates the
   open PR with a comment" if the branch has one. Then run
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/finalize-git.sh" --push-only --pr-title "<title>" --pr-body-file .bf/tmp/pr-body.md`.
   It pushes every commit on the branch and prints the PR URL. On a non-zero exit, show the stderr, follow
   the recovery in the script header, then rerun.
4. Report the commit sha, the PR URL if any, and the test result.

## Step up to solo

Say it and go on. Ask first only when the user chose `tiny`. Before the playbook starts:
1. When the user has changes of their own, ask whether to stash those files, except a file that `tiny`
   also edited. Do it now, because `git stash` fails after step 2.
2. Run `git add -N -- <new files>` for the files that `tiny` created. The playbook leaves files that are
   untracked at its start out of the change.
3. Add the findings to the request. When the playbook asks about uncommitted changes, answer "keep them
   in scope".

## Separate work

The user chose separate work beside an unfinished run in **Route** step 2 of the front door. Every size
follows this before its first edit or init. Steps 1 and 2 apply only when the checkout is on the
`feature_branch` of the other run. From any other branch, also the default branch, skip them and go on as
if that run did not exist: section 6, the playbook or init handles the branch as usual. A new POC uses no
git and skips them too.

1. The work starts from the default branch. When `git status --porcelain --untracked-files=no` lists
   edits, ask one question first: commit them on this branch, stash them, or stop. Never move them without
   that answer. Name the slug in the message of the stash, because other sessions share the stash list.
2. Use a slug for which no branch `feat/<slug>` exists. For `team`, run init with `--branch new`, which
   would check out an existing one. For `tiny` and `solo`, run
   `git checkout --no-track -b feat/<slug> <base>`, and answer the playbook's branch question with
   "continue here". This command prints `<base>`:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/changed-packages.sh" --print-base`
3. From every branch: when the other run has the solo marker, its `brief` has no `- Archived state:` line
   and `state-ops.sh` returns a run that is not `done`, run `state-ops.sh --archive` without a question.
   Unless the user closed that run, add `- Archived state: <printed path>` under `## Decisions` of that
   `brief`. `team`: init replaces the current run. Unless the user closed that run, say so before init,
   with the command that returns to it: `/bf:team resume <its slug>`. Add `- Separate from: <its slug>`
   under `## Decisions` of the new `brief`. When step 2 left a branch, also before a step up, end the
   line with ` on <that branch>`.
4. When the work ends and step 2 left a branch, go back to that branch and restore the stash of step 1.
   Before that, when the work is not committed, ask one question: commit it on its own branch, or stay
   there. After a restart, the branch is in the `- Separate from:` line, or else in a
   `checkout: moving from <branch> to feat/<slug>` entry of `git reflog`, where `<branch>` is the
   `feature_branch` of the other run. With neither, check out nothing. In every case, when the other run
   is not finished, write its slug to the file `current`, as **Resume** step 1 of the front door does,
   and name `/bf:team resume <its slug>`. When its `brief` also has an `- Archived state:` line, archive
   a `done` state, or one that the user left in **Resume** (name its path), then move the file at the
   path in the line back to `.bf/sessions/build-state.json`. Move the `session-log.md`, `temp.md` and
   `untracked-at-start` files with the same prefix to `.bf/sessions/<build_timestamp>-<slug>-<name>`,
   with both values from the state, because `--archive` can add a number to the prefix. Then remove the
   line. When another unfinished state is there, or the user stays on the other branch, move nothing,
   keep the line and name the path. Tell the user where the session is now.
