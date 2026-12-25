# Size tiny

The whole change fits in one message. This session does the work itself, with one reviewer and one
question to the user. `${CLAUDE_PLUGIN_ROOT}` is the plugin root. "The request" is the user's input
without `--size`. Create no board, brief, build state, session log or worktree. Run no `board-smoke.sh` or paid eval.

## 1. Look

1. Run `git status --short` before any edit. Note each modified file that the change will touch.
2. Resolve the `dev`, `testing`, `git` and `code-review` conventions:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/scan-conventions/scripts/resolve-conventions.sh" dev testing git code-review`.
   Read `dev` in full.
3. Read the code that the change touches, and the tests for that code.
4. If the change no longer fits in one message, go to **Step up** in the front door. Step up keeps the edits.

## 2. Edit

1. For a fix, write the failing test first and run it to see it fail. If the cause is not what it
   seemed, go to **Step up**.
2. Make the edit. Keep it to what the request describes.
3. If the change alters behavior and the repo has tests for that code, add or update one test.## 3. Test

1. Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/detect-stack.sh"` to find the test and lint commands.
2. Run the nearest tests and the lint. Fix what the change broke.
3. If no such command exists, say so in the question. Never claim that tests passed.

## 4. Review

Start exactly one reviewer with the `Agent` tool, fresh, with `model: sonnet`. Give it:

- The request.
- The diff of the changed paths. Use `git diff HEAD -- <paths>`. For each new file add
  `git diff --no-index -- /dev/null <file>`. It exits 1 when there is a diff, which is not an error.
- The paths of the `dev`, `testing` and `code-review` conventions.
- The rule: report problems only, edit nothing, run no `board-smoke.sh` or paid eval.

Fix the real findings once, then run the tests again. Start no second review. If the fix is larger
than the change itself, or a finding needs a new decision about behavior, go to **Step up**.

## 5. Ask

If the request already gave the choice (commit, PR, or leave it), skip this step and use it.
Otherwise ask one question with three choices: commit only, commit and open a PR, or leave the
change uncommitted. Show above it:

- The diff summary (`git diff --stat`, plus the new files).
- The test result, or the statement that no tests exist.
- Each finding that you did not fix.
- Each file that already held the user's own uncommitted changes, from the Look step.

## 6. Commit

Skip this step if the user chose to leave the change uncommitted.

1. On the default branch, run `git checkout -b feat/<slug>`. Use `fix/<slug>` when the `git`
   convention says so. The uncommitted changes come along. Never commit on the default branch.
2. Stage by explicit path: `git add -- <paths>`. List only the files of this change.
3. Commit: `git commit -m "<msg>" -- <paths>`. Use the prefix that the `git` convention gives. The
   user's other changes stay out, staged or not.
4. If the user chose a PR, write the body to `<working directory>/.bf/tmp/pr-body.md` with the Write
   tool. Then run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/finalize-git.sh" --push-only --pr-title "<title>" --pr-body-file .bf/tmp/pr-body.md`.
   It pushes every commit on the branch and prints the PR URL.
5. Report the commit sha, the PR URL if any, and the test result.
