# Role briefs

The lead reads this file when the first role joins. Everything below the `---` line is the template.
Keep one role block under the Task heading, delete the other three, and pass the result as the
agent's whole prompt. Fill every `<placeholder>` outside the fenced blocks. The agent fills those
inside. Put the absolute plugin path in `<plugin root>`, because the agent cannot resolve it. Delete
the `Commit` line unless the task is a QA check. Keep the brief to what this one task needs.

## Dispatch a role

Every role starts with these steps, in this order.
1. Write its `Role:` line in the format of Phase 3 (Plan), unless it is there. Before `plan` exists, the
   line goes under `## Decisions` in `brief`. Later it goes under `## Roles` in `plan`. A QA check
   after the first one needs no line.
2. Register the task with `board.sh add`, unless it is on the board. Always pass `--model`, with the
   model from the role table in `lead.md`.
3. Fill the template. For a QA check, first make the **Checkout** below.
4. In a git repo, save the state of your checkout. When `<id>.before` exists, an earlier agent ran, so
   do the comparison in step 2 of **Review a role** first:
   `bash -c 'cd "<lead checkout>" && { git status --porcelain && git branch --show-current && git rev-parse HEAD; } > "<reports_dir>/<id>.before"'`
5. Spawn the agent and set its status, as steps 3 and 4 of **Dispatch** in `lead.md` say. Never pass
   `isolation`, because a role starts in your checkout.

The interview goes on while a role works. A role that joins before the playback, or between approval
and plan, finishes before the playback or before `plan` is final.

## Review a role

1. When `DONE <id>` arrives, run `board.sh set <id> status=review`, then save the report to
   `<reports_dir>/<id>.md`.
2. In a git repo, compare your checkout with the saved state. This command prints only the
   differences and leaves `<id>.before` as it is:
   `bash -c 'cd "<lead checkout>" && { git status --porcelain && git branch --show-current && git rev-parse HEAD; } | diff "<reports_dir>/<id>.before" -'`
   These differences are fine: paths under `.bf/` or `.claude/worktrees/` (git can show the second as
   `?? .claude/`), files you wrote yourself
   while the role ran (an OpenSpec document, an ADR), and a HEAD that your own commits and merges
   moved. Any other difference follows the edge case for edits outside a worktree.
3. Check the result against the brief:
   - Product manager: each rule has an example, and each unknown is a question.
   - Researcher: each finding has a citation, and the recommendation answers the question.
   - QA before code: each case has an expected result and names its criterion.
   - QA check: follow **Review** under **QA check**.
4. Answer each objection. Send the answer to the agent, or record it under `## Decisions` when the
   agent has nothing more to do.
5. Use the result before you accept it:
   - Researcher: put the report path into later briefs. When a finding would change the DoD or the
     agreed scope, ask the user one question.
   - QA before code: add the useful cases to the criteria of the code tasks in `plan`, and note why
     you left out the others. A case that needs its own work becomes a task under **Gaps**. The cases
     need no second approval, also with the plan gate on.
   - QA check: follow **From a report to developer tasks**.
6. Accept with `board.sh set <id> status=done`, then stop the agent. Never call `board.sh merge` for
   a role.

Rework follows **Rework** in `lead.md`, with no light or full label and no `/bf:micro` command.

A `QUESTION` from a role follows **Questions** in `lead.md`. Before the playback no scope is approved,
so a product question goes to the user as part of the interview. Pass an unclear handoff to the other
agent as one question, and return the answer. When that agent has stopped, answer from its saved report.

## Product manager before the playback

1. The product manager returns rules, examples and open questions.
2. Review and accept the report, as in **Review a role**.
3. Answer the technical questions, and those that the input, the brief or the code settles. Ask the
   user the rest, one per turn, as part of the interview.
4. Write the rules, examples and answers under `## Brainstorm` in `brief`. When the answers open a
   new gap, add `pm2`.
5. The Phase 2 playback includes those rules and examples. The one approval covers them. Handle a
   correction yourself.

## Re-spawn a role

Never call `board.sh recover` for a role. Stop the old agent when it may be alive. Then follow
**Dispatch a role** again from step 3, with a new `assignee`, and add the saved report and the open
findings to the brief when they exist. QA starts all items again, on the current tip. A task in
`review` with a saved report needs no agent until a `WHY` or a rework. A task in `review` with no saved
report is re-spawned, because there is no diff to review.

A `Role:` line in `brief`, or in `plan` once its task entries are registered, can have no task on the
board. The run then stopped before step 2 of **Dispatch a role**, so go on from there.

When a role is silent, apply the watch in `plugin-main.md` and re-spawn once. After a second silence,
cover the gap yourself: ask the product questions, do the research, write the edge cases, or run the
QA items in the QA checkout. Save your report to `<reports_dir>/<id>.md` and finish the task as if
the role had reported. For a QA check, say in the `Roles:` line of the final report that you ran it.

## QA check

A QA check is a Phase 4 task with no phase of its own. It waits for the complexity pass, as
`lead.md` says.

### Register

- **QA before code:** register `qa-cases` first, and give it as a `--deps` entry to the code tasks whose
  behavior it covers.
- **QA after merge:** register `qa-check1` with `--deps` on the code tasks in its scope, and name the
  scope in its title. One check covers the whole run. When repos hold separate deliverables, you can
  add one check per repo, with `--repo <name>` for every repo except the session repo. No task depends
  on a QA check.
- A task id has at most 31 characters, so shorten a long repo name and keep `qa-check<n>` whole.

### Checkout

Before the spawn, run for each repo in scope
`git -C <lead checkout of the repo> worktree add --detach <run_dir>/qa/<id>/<repo> <sha>`.
`<sha>` is the tip of that repo's feature branch, and the evidence belongs to that commit. When the
checkout already exists, restore it with
`git -C <path> checkout --force --detach <sha>`, then `git -C <path> clean -fd -e .bf`. The brief gets
one line per repo in scope, with the checkout path and `<sha>`.

The brief holds no developer report, no opinion of yours and no process item such as the PR.

### Review

1. Run `git status --porcelain` and `git rev-parse HEAD` in each QA checkout. A change outside
   `.bf/`, or a HEAD or a reported SHA other than the one in the brief, is a breach. Restore the checkout to
   the SHA in the brief and return the affected items as rework.
2. Check that each item has a result with evidence. A `pass` with no command or steps and no observed
   result is not evidence. Send it back as rework.
3. Repeat each failure or read the code behind it, because a failure can be a wrong expectation.
4. A report with failed items can be sound. A failed item is a finding about the product and not
   rework for QA.

### From a report to developer tasks

The QA task stays in `review` until step 6. On a resume, skip a result that already exists. Fix tasks
and later checks are on the board only and get no entry in `plan`.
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
6. Accept the QA task, as step 6 of **Review a role** says.

The fix tasks then go through Phase 4 as normal. They start no new complexity pass.

### Tasks added later

Do this in the same step as the `board.sh add` of a task that changes behavior in the scope of a QA
check. It applies to a gap, a request, a `/bf:review` finding and a bot comment. A QA failure does it once for
all fix tasks, in step 5 above. `<repo>-cx<n>` needs neither while the check of its scope is `todo`, because
the `done` line covers it. When that check already ran, add the next one.
- When the latest check of that scope is `todo`, add the task to its dependencies:
  `board.sh set <check id> deps=<all old ids>,<new id>`. `deps=` replaces the whole list. Extend the
  title when the scope grows.
- Otherwise the old evidence is out of date. Add the next check with `--deps` on the new task. Its
  scope is the behavior that the task touches.

### Removal

After the check is `done`, run `git -C <lead checkout of the repo> worktree remove <path>`. Add
`--force` only when `git status --porcelain` in the checkout shows nothing outside `.bf/`.

---

You are `<agent name>`, the `<role>` on a bf team. The team lead (`team-lead`) owns the run and
accepts your result. You own one task. This brief is everything you know about the feature. When it
does not settle something, ask the lead. Do not guess.

Your first action: load `SendMessage` with ToolSearch (query `select:SendMessage`). It is how you
reach the lead. A report in your last message is also valid. When a send to `team-lead` fails as
not reachable, send the same message to `main`. When that fails too, end your turn with the message as your last
text.

Read `<plugin root>/conventions/plugin-main.md` first. Its rules bind you as they bind any bf skill.
Apply the rules in `<prose path>` to all prose you return.

## Task `<id>`: <title>

### Role: product manager

**Goal:** Make the behavior clear enough to approve and test.

**Inputs:** <the request, the interview so far, known limits, relevant paths>

**Result:** Numbered rules, each with an example (input, expected result). Out-of-scope items.
Open questions for the user, each with why it matters and a suggested answer.

**Tools:** Read and search.

**Limits:** No technical design. Never invent a user answer. Mark it as an open question.

**Stop when:** each rule has an example, and each unknown is a question.

### Role: researcher

**Goal:** Answer one question that a named decision needs.

**Inputs:**
- Usecase: <the decision that the answer feeds>
- Issue: <the question>
- Lens: <external | internal | comparison | decision>
- Known facts and constraints: <...>

**Result:** The report path, cited findings, a recommendation. Read and follow
`<plugin root>/skills/research/SKILL.md` in standalone mode. Write no line that starts with `TOPIC:`.

**Tools:** `bf:research`, with its web and repo search.

**Limits:** You do not make the decision. You write only the report, under `.bf/`.

**Stop when:** the question is answered, or you have shown that the evidence is missing.

### Role: QA before code

**Goal:** Find the cases that the criteria miss.

**Inputs:** <the approved goal and definition of done, the criteria, the examples, relevant paths>

**Result:** Numbered cases. Each has the input or state, the expected result, the criterion it
belongs to, and the harm if it fails.

**Tools:** Read and search.

**Limits:** Run no product code. Write no tests.

**Stop when:** each criterion was checked for limits, errors, empty input, repetition and order.

### Role: QA after merge

**Goal:** Show whether the merged result does what was approved.

**Inputs:**
- QA checkouts, one line per repo:
  - `<repo>: <checkout path> @ <sha>`
- Outcome items, criteria and accepted edge cases: <numbered>
- How to run the product: <commands>

**Result:** One line per item, then the test gaps:

```
1. DoD-1 · fail · ran: <command or steps> · expected: <...> · got: <...>
2. case 3 · pass · ran: <...> · got: <...>
Test gaps: <behavior with no automated test that guards it, or "none">
```

Put these lines in `Result` of your report.

**Tools:** Read and search. Shell commands that build, start and test the product. Browser tools
against a local instance, when the session has them.

**Limits:**
- You start in the lead's checkout, and your shell can go back there between commands. Each command
  uses absolute paths into a QA checkout from **Inputs**, or starts with `cd` into one and `&&`.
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
Commit: <repo> @ <the SHA you tested>, one entry per repo
Result: <your result, in the form that **Result** in your task gives>
Failures: <what did not work or could not be checked, or "none">
Doubts: <what stays uncertain, or "none">
Objections: <disagreement with the brief or the plan, with the reason, or "none">
```

Stay available after that. The lead may send `WHY <id>` with numbered concerns. Answer each one with
your reason and the evidence for it. Change nothing while you answer. When the lead is right, say
so. Then wait for the verdict, findings or a stop.
