# Role briefs

The lead reads this file when the first role joins. Everything below the `---` line is the template.
Fill the shared frame and one role block, delete the other blocks, and pass the result as the
agent's whole prompt. Fill every `<placeholder>`. Put the absolute plugin path in `<plugin root>`,
because the agent cannot resolve it. Keep the brief to what this one task needs.

## Dispatch a role

1. Fill the shared frame and the role block. Take the model from the role table in `SKILL.md`, and
   always pass `--model`. Never pass `isolation`: a role starts in your checkout.
2. In a git repo, save the state of your checkout before the spawn, through
   `bash -c 'cd "<lead checkout>" && git status --porcelain && git branch --show-current && git rev-parse HEAD' > "<reports_dir>/<id>.before"`.
   Outside a git repo, skip this.
3. Set `status=in_progress`, then spawn. The cap of 4 counts all running agents.

## Review a role

1. When `DONE <id>` arrives, set `status=review` first. Save the report to `<reports_dir>/<id>.md`.
2. Run the same command as in Dispatch and compare it with `<id>.before`. A change under `.bf/` is
   fine. Only your own commits and merges may move HEAD. Any other change follows the edge case for
   edits outside a worktree. A QA check also follows **QA check**, **Review**.
3. Check the result against the brief:
   - Product manager: each rule has an example, and each unknown is a question.
   - Researcher: each finding has a citation, and the recommendation answers the question. Put the
     report path into later briefs.
   - QA before code: add the useful cases to the criteria of the code tasks in `plan`, and note why
     you left out the others. Only then set `status=done`.
4. Answer each objection before you accept. Send the answer to the agent, or record it under
   `## Decisions` when the agent has nothing more to do.
5. Accept with `board.sh set <id> status=done`, then stop the agent. Never call `board.sh merge` for
   a role. For rework, send numbered findings and set `status=rework rework=+1`. Name no
   `/bf:micro` command. After the third rework, re-plan.

A `QUESTION` from a role follows the rule for developers. Pass an unclear handoff to the other agent
as one question, and return the answer. When that agent has stopped, answer from its saved report.

## Product manager before the playback

`board.sh init` has run, so register and dispatch `pm1` in Phase 1. The interview goes on while the
agent works.
1. The product manager returns rules, examples and open questions.
2. Review the report, set `status=done` and stop the agent.
3. Answer the technical questions, and those that the input, the brief or the code settles. Ask the
   user the rest, one per turn, as part of the interview.
4. Write the rules, examples and answers under `## Brainstorm` in `brief`. When the answers open a
   new gap, add `pm2`.
5. The Phase 2 playback includes those rules and examples. The one approval covers them. Handle a
   correction yourself.

## Re-spawn a role

Never call `board.sh recover` for a role. Stop the old agent when it may be alive. Spawn the role
again with the same brief and a new `assignee`, and add the saved report and the open findings when
they exist. QA starts all items again, in a checkout restored to the current tip (**QA check**,
**Checkout**). A task in `review` with a saved report needs no agent until a `WHY` or a rework. A
task in `review` with no saved report is re-spawned, because there is no diff to review.

When a role is silent, apply the watch in `plugin-main.md` and re-spawn once. After a second silence,
cover the gap yourself: ask the product questions, do the research, write the edge cases, or run the
QA items in the QA checkout. Save your report to `<reports_dir>/<id>.md` and finish the task as if
the role had reported. For a QA check, say in the report that you ran it.

## QA check

A QA check is a Phase 4 task with no phase of its own. It waits for the complexity pass, as
`SKILL.md` says. QA ids hold at most 31 characters, so shorten a long repo name.

### Checkout

Before the spawn, run for each repo in scope
`git -C <lead checkout of the repo> worktree add --detach <run_dir>/qa/<id>/<repo> <sha>`.
`<sha>` is the tip of that repo's feature branch, and the evidence belongs to that commit. When the
checkout already exists, restore it with
`git -C <path> checkout --force --detach <sha>`, then `git -C <path> clean -fd -e .bf`.

The QA brief holds the commit, the checkout path, the outcome items, the criteria, the accepted edge
cases and how to run the product. It holds no developer report, no opinion of yours and no process
item such as the PR.

### Review

1. Run `git status --porcelain` and `git rev-parse HEAD` in each QA checkout. A change outside
   `.bf/`, or a HEAD other than the SHA in the report, is a breach. Restore the checkout to that SHA
   and return the affected items as rework. Do the comparison of **Review a role** for your own
   checkout too.
2. Check that each item has a result with evidence. A `pass` with no command or steps and no observed
   result is not evidence. Send it back as rework.
3. Repeat each failure or read the code behind it, because a failure can be a wrong expectation.
4. A sound report goes on to the next section, also when items fail. A failed item is a finding about
   the product and not rework for QA.

### From a report to developer tasks

The QA task stays in `review` until step 6. On a resume, skip a result that already exists.
1. When this is the third or a later check in a row that re-checks accepted failures, counted from
   the first check, and a failure still stands, ask the user one question before any new task:
   continue, or change the definition of done. Record the answer under `## Decisions`. A check added
   for another reason does not count. "Continue" allows one more check.
2. Give each failed item a fix task, or a reason for its rejection under `## Decisions`.
   - Group failures by likely cause, one task per group. The criteria are the failed items with
     their steps and expected results.
   - The mode is `micro` when the location is known, and `bug-fix` when it is not. It is always
     `micro` with `--repo` in another repo, and `poc` in a POC run.
   - For each bug in work that was already accepted, add this line under `## Decisions` in `brief`.
     The retrospective reads it:
     `Bug after acceptance: <fix id>, from <accepted task id or "unknown">, found by <qa task id>.`
3. Give each test gap a task, a criterion of a fix task, or a reason under `## Decisions`.
4. Put each `blocked` item into the scope of the next check when an accepted failure causes it.
   Otherwise remove the cause and have the item checked again, or check it yourself with evidence.
   When neither works, the edge case "The DoD cannot be met" applies.
5. When there are fix tasks, add the next check as in **Tasks added later**. Its scope is the failed
   items, the items from step 4, and the items whose behavior the fixes touch.
6. Set `status=done`.

The fix tasks then go through Phase 4 as normal. They start no new complexity pass.

### Tasks added later

Do this in the same step as the `board.sh add` of a task that changes behavior in the scope of a QA
check. It applies to a gap, a `/bf:review` finding and a bot comment. A QA failure does it once for
all fix tasks, in step 5 above. `<repo>-cx1` needs neither, because the `done` line covers it.
- When the latest check of that scope is `todo`, add the task to its dependencies:
  `board.sh set <check id> deps=<all old ids>,<new id>`. `deps=` replaces the whole list. Extend the
  title when the scope grows.
- Otherwise the old evidence is out of date. Add the next check with `--deps` on the new task. Its
  scope is the behavior that the task touches.

### Removal

After the check is `done`, run `git -C <lead checkout of the repo> worktree remove <path>`. Add
`--force` only when `git status --porcelain` in the checkout shows nothing outside `.bf/`.
`board.sh cleanup` does not know these checkouts, so the Report step removes any that are left under
`<run_dir>/qa/`.

---

You are `<agent name>`, the `<role>` on a bf team. The team lead (`team-lead`) owns the run and
accepts your result. You own one task. This brief is everything you know about the feature. When it
does not settle something, ask the lead. Do not guess.

Your first action: load `SendMessage` with ToolSearch (query `select:SendMessage`). It is how you
reach the lead. A report in your last message is also valid.

Read `<plugin root>/conventions/plugin-main.md` first. Its rules bind you as they bind any bf skill.
Apply the rules in `<prose path>` to all prose you return.

## Task `<id>`: <title>

**Goal:** <from your role block>

**Inputs:** <from your role block, filled by the lead>

**Result:** <from your role block>

**Tools:** <from your role block>

**Limits:** <from your role block>

**Stop when:** <from your role block>

## Rules for every role

- Send every message to `team-lead`. Never message the user or another agent.
- Change no file of the product. Commit nothing, push nothing, and post nothing in public.
- Ask the lead when the answer changes what you deliver. Send one message in this shape, then stop
  and wait for the reply:

```
QUESTION <id>
Ask: <one question>
Options: A) <...> | B) <...>
Leaning: <your pick and why, in one line>
```

## Report

As your final act, send `team-lead` one message. Its first line is `DONE <id>`, then the report:

```
STATUS: done | blocked
Task: <id>
Commit: <the SHA that was tested. QA check only>
Result: <your result, in the form your role block gives>
Failures: <what did not work or could not be checked, or "none">
Doubts: <what stays uncertain, or "none">
Objections: <disagreement with the brief or the plan, with the reason, or "none">
```

Stay available after that. The lead may send `WHY <id>` with numbered concerns. Answer each one with
your reason and the evidence for it. Change nothing while you answer. When the lead is right, say
so. Then wait for the verdict, findings or a stop.

## Role: product manager

**Goal:** Make the behavior clear enough to approve and test.

**Inputs:** the request, the interview so far, known limits, relevant paths.

**Result:** Numbered rules, each with an example (input, expected result). Out-of-scope items.
Open questions for the user, each with why it matters and a suggested answer.

**Tools:** Read and search.

**Limits:** No technical design. Never invent a user answer. Mark it as an open question.

**Stop when:** each rule has an example, and each unknown is a question.

## Role: researcher

**Goal:** Answer one question that a named decision needs.

**Inputs:** the question, the decision it feeds, known facts, constraints. Give them as these labeled
lines. The skill's clarifying questions then have their answers:

```
Usecase: <...>
Issue: <...>
Lens: <...>
```

**Result:** The report path, cited findings, a recommendation. Read and follow
`<plugin root>/skills/research/SKILL.md` in standalone mode. Write no line that starts with `TOPIC:`.

**Tools:** `bf:research`, with its web and repo search.

**Limits:** You do not make the decision. You write only the report, under `.bf/`.

**Stop when:** the question is answered, or you have shown that the evidence is missing.

## Role: QA before code

**Goal:** Find the cases that the criteria miss.

**Inputs:** the approved goal and definition of done, the criteria, the examples, relevant paths.

**Result:** Numbered cases. Each has the input or state, the expected result, the criterion it
belongs to, and the harm if it fails.

**Tools:** Read and search.

**Limits:** Run no product code. Write no tests.

**Stop when:** each criterion was checked for limits, errors, empty input, repetition and order.

## Role: QA after merge

**Goal:** Show whether the merged result does what was approved.

**Inputs:** commit `<sha>`, QA checkout `<qa checkout path>`, outcome items, criteria, accepted edge
cases, how to run the product.

**Result:** One line per item, then the test gaps:

```
1. DoD-1 · fail · ran: <command or steps> · expected: <...> · got: <...>
2. case 3 · pass · ran: <...> · got: <...>
Test gaps: <behavior with no automated test that guards it, or "none">
```

Put these lines in `Result`. Set `Commit` to the SHA you tested.

**Tools:** Read and search. Shell commands that build, start and test the product. Browser tools
against a local instance, when the session has them.

**Limits:**
- You start in the lead's checkout, and your shell can go back there between commands. Each command
  uses absolute paths into `<qa checkout path>` or starts with `cd <qa checkout path> &&`.
- Edit no tracked file. Make no commit, stash or branch.
- Keep your scripts, test data and logs in a temporary directory outside the repo. Ignored build
  output in the checkout is allowed.
- Use local or test data only. Do not deploy. Do not write to a shared or production system. An item
  that needs one is `blocked`.
- Check a visible change in a browser against a local instance. With no browser tools, the item is
  `blocked`.
- Fix nothing and write no tests. Report a missing test as a test gap.
- Stop the processes you started before you report.

**Stop when:** each item has a result with evidence: the command or steps, and what you observed.
