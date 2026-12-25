# Size tiny

The whole change fits in one message. This session does the work itself, with one reviewer and one
question to the user. Create no board, brief, build state, session log or worktree.

Go to **Step up** in the front door, and keep the edits, as soon as one of these is true:

- The change no longer fits in one message.
- The cause is not what it seemed.
- The fix after the review would be larger than the change itself.
- The work needs a new decision about behavior.

## 1. Look

1. Run `git status --short` before any edit. Note each modified file that the change will touch.
2. Resolve the `dev`, `testing`, `git` and `code-review` conventions:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/scan-conventions/scripts/resolve-conventions.sh" dev testing git code-review`.
   Read `dev` in full.
3. Read the code that the change touches, and the tests for that code.

## 2. Edit

1. For a fix, write the failing test first and run it to see it fail.
2. Make the edit. Keep it to what the request describes.
3. If the change alters behavior and the repo has tests for that code, add or update one test.

## 3. Test

1. Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/detect-stack.sh"` to find the test and lint commands.
2. Run the nearest tests and the lint. Fix what the change broke.
3. If no such command exists, say so in the question. Never claim that tests passed.

## 4. Review

Start exactly one reviewer with the `Agent` tool, fresh, with `model: sonnet`. Give it:

- The request.
- The diff of the changed paths. Use `git diff HEAD -- <paths>`. For each new file add
  `git diff --no-index -- /dev/null <file>`. It exits 1 when there is a diff, which is not an error.
- The paths of the `dev`, `testing` and `code-review` conventions.
- The rule: report problems only, edit nothing.

Fix the real findings once, then run the tests again. Start no second review.

## 5. Ask

Show the points below, then ask one question with three choices: commit only, commit and open a PR,
or leave the change uncommitted. If the request already gave the choice, show the points and go on
without the question.

- The diff summary (`git diff HEAD --stat -- <paths>`, plus the new files).
- The test result, or the statement that no tests exist.
- Each finding that you did not fix.
- Each changed file that already held the user's own uncommitted changes (step 1). A commit takes the
  whole file, so it includes them.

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
