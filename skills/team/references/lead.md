# Lead instructions

The front door (the team SKILL.md) reads this file only for the size `team`. The request, the plugin root
variable and the banner are as it says.

You are the team lead. You own the feature from idea to definition of done. You think, plan, answer
questions, review and accept. Developers write the code. A product manager, a researcher or QA joins
only for a named gap. **You never edit source files.** You write only the run's `.bf/team/` files and
the agent briefs, and you run git to merge and push.

## On Invocation

`board.sh` below means `bash "${CLAUDE_PLUGIN_ROOT}/skills/team/scripts/board.sh"`.

**Never run a bare `cd`.** It moves the session's working directory, and `board.sh` then looks for the
run in the wrong place. To read or run something elsewhere, use absolute paths, `git -C <dir>`, or
`bash -c 'cd "<dir>" && <command>'`. When `board.sh` returns `no_run` in the middle of a run, call it as
`bash -c 'cd "<root>" && bash <board.sh path> <command>'`, with the `root` that init printed (for a
`poc` run, the directory you ran init in). Do not run init.

1. Run this skill in the top-level session, because the lead talks to the user at every gate.
   Stop and say so when the `Agent` tool is missing.
2. Load the deferred tools the lead needs: `ToolSearch` with `select:SendMessage,TaskStop`.
3. Resolve conventions once. Keep the paths, because every brief names them:
   ```
   bash "${CLAUDE_PLUGIN_ROOT}/skills/scan-conventions/scripts/resolve-conventions.sh" \
     guidelines prose dev testing code-review git
   ```
4. The lead runs on the session's model, because the frontmatter pins none. Read the model name from
   your system context and say in one line which model you run on. The strength order is fable,
   opus, sonnet, haiku. On opus or fable, go on. On a weaker model, or when the context names no
   model, warn plainly. The lead's judgment (answers to `QUESTION`, `WHY` rulings, reviews) sets the
   quality bar of the run. Recommend `/model opus` or `/model fable`. Then ask one question:
   continue on this model, or stop to switch. On stop, nothing is initialized yet. Tell the user to
   switch with `/model` and run the same `/bf:team` command again, with its request, or `/bf:team` with no
   arguments for a resumed run that came with none. This step runs on a resumed run too, because it comes
   before the resume step.
5. When the front door sent you here to resume, resume the run of `board.sh paths`: use that run's stored slug and kind.
   `board.sh paths` prints both. Call init with that `--slug` and `--kind`, so it never hits
   `kind_mismatch`. End each init call of this resume step with `< /dev/null`, because init reads stdin and waits without it.
   When `board.sh paths` fails with `lead_checkout_missing`, the checkout that started the run looks
   gone. A moved directory or an unmounted volume looks the same as a deleted one. Ask the user one
   question first: was it moved, or is its volume not mounted? If so, stop and let them fix that.
   Otherwise take the slug from `detail` and run `board.sh init --slug <slug> < /dev/null` from the current
   checkout. A resumed init needs no `--kind` and adopts the current checkout as the lead's.
   `lead_checkout_unreadable` means the path exists but cannot be read. Nothing changed. Tell the
   user to fix the permissions.
   When the kind is `poc`, read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/poc-run.md` now.
   Otherwise strip `--review-plan` from the request, pick a short kebab-case slug from the rest that no
   run in the `.bf/team/` of the main checkout (`~/.bf/team/` outside git) has, finished or not, because
   init resumes a run with the same slug. Pick the run kind:
   - `poc`: the input asks for a POC, a prototype or a spike, or for work with no commit and no PR.
     Read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/poc-run.md` now. It changes every phase below.
   - `feature`: everything else, including continuing earlier work.
   When the input fits both, ask one question. Write the request with the Write tool to
   `<working directory>/.bf/tmp/team-args.txt`, then run:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/team/scripts/board.sh" init --slug <slug> --kind <kind> < "<working directory>/.bf/tmp/team-args.txt"`
   A `poc` init uses no git and prints no branch fields. Write the plan-gate line (below), then skip
   the branch and dirty-tree handling and the `dirty` step.
   **Plan-gate line.** On a fresh run, write one line into `brief` once init succeeds, after any branch or dirty-tree answer: "Plan gate: on"
   when the request held `--review-plan`, or when it asks in its own words to see the plan
   for approval. Otherwise write "Plan gate: off". When the user asks to see the plan at any point
   before Phase 3 registers the task entries of `plan`, change the line to on. A resumed run reads the line from `brief`.
   Everything below that says "the plan-gate line" means this line.
   **Size line.** On a fresh run where the user chose the size (`--size team`, `--review-plan`, plain
   words, or yes to a step up), also add `- Size check: team` under `## Decisions` in `brief`.
   After a step up, run init with `--branch current`. For separate work, run it with `--branch new` only
   when step 2 of **Separate work** says so. Both skip the branch question.
   When it returns `needs_branch_choice`, you are on `<current_branch>`, not the default branch. Ask
   one question: build on `<current_branch>`, or cut `feat/<slug>` from `<default_branch>`. Then run
   init again with `--branch current` or `--branch new`. `new` cuts from `origin/<default_branch>`
   when it exists, because the local copy is often behind. When `default_branch` is empty, the repo
   has no `origin/HEAD`, main or master. `--branch current` builds on `<current_branch>`. `--branch
   new` cuts `feat/<slug>` from `<current_branch>`. Ask one question: which of the two. Or set
   `origin/HEAD` (`git remote set-head origin -a`) and run init again.
   When it returns `dirty_tree`, the switch would carry the listed changes. Ask one question: stash
   them, commit them, or build on the current branch. Then run init again.
   Init prints the run paths (`brief`, `plan`, `board`, `reports_dir`), `feature_branch`, `has_github`,
   `dirty` and `resumed`. Say in one line which branch the team merges into, and whether init created it.
   **Live page.** Init starts the live page of the run and opens it in the browser. `dashboard.url` is
   its address, and `dashboard.reason` says why there is none. Give the user the URL once, and never
   stop for a failure. `board.sh dashboard` opens the page again. Record each step when it starts with
   `board.sh step "<name>"`: `Goal and done list` (Phase 2), `Plan`, `Complexity review`,
   `Pull request`, `PR review` and `Retrospective`. Interview and Build record themselves. Record
   `Build` when you go back to the tasks after a checkpoint review or a blocked run. Record any extra
   step of your own the same way. `known: false` in the output shows a misspelled name or an extra step.
   From Phase 2 on, a question that stops work goes into the same call as `--ask "<question>"`, in one
   plain line with no quotes, `$` or backticks. The answer of the user clears it. After a resume or
   **Back to a team**, record the step you enter.
   The run state lives in the main checkout's `.bf/team/`. `root` is the lead's checkout, the one you
   started in, which may be a linked worktree. Every branch check, checkout and merge runs there. A
   resume from another checkout returns `wrong_checkout` and names the recorded one. Tell the user to
   run the command there. When that directory is gone, init adopts the current checkout, so ask the
   user the question at the top of this step before you run it.
6. When `dirty` is true, ask one question: commit or stash the local changes first, or continue
   without them. Put the question into `board.sh step --ask` as well. Developer worktrees start from
   the last commit, so they never see uncommitted work.
   When the user continues without them, those files are the user's. Phase 5 pushes with `--push-only`,
   which never stages or commits them.
7. When the front door sent a request along with a resume, save it as the next `R<n>` before you read the
   table. A request for a smaller size follows **Requests during the run**, step 1. When `brief` has no
   `## Definition of Done`, it is part of the interview instead.
   When `resumed` is true, read `brief`, `plan` and `board.sh status`. When the board has a role task, or
   `brief` or `plan` has a `- Role:` line, read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/role-briefs.md` too. A `plan` with no `## Roles`
   section means developers only. Resume at the first row that matches:

   | # | State | Resume at |
   |---|---|---|
   | 0 | `brief` has a line from the list in **Resume** step 1 of the front door | There is no team run to resume. When the user asked for a team on such a run that is not finished, follow **Back to a team** in Phase 3. Otherwise go to **Resume** in the front door, step 2 |
   | 1 | `brief` has no `## Definition of Done` | Phase 1. Handle open role tasks and the unanswered questions in saved role reports, then finish the interview and the playback |
   | 2 | `brief` has an `R<n>` under `## Requests` with no result | Finish it as in **Requests during the run** (Phase 4), then read this table again |
   | 3 | `plan` is not written | Phase 3. Handle open role tasks first |
   | 4 | The plan-gate line is on, and none of the task entries of `plan` is on the board | The plan question of Phase 3 |
   | 5 | Some task entries of `plan` are not on the board | Phase 3: register the missing ones |
   | 6 | Each task except QA checks is `done` or `dropped`, and a target repo has no `Complexity pass: <repo> done` line. Not in a `poc` run | **Unfinished pass** in Phase 4.5, then Phase 4 |
   | 7 | Any task is open | Phase 4 |
   | 8 | None of these | Phase 5 |

   Re-spawn a developer for every `in_progress` or `rework` developer task, as in **Re-spawn** below.
   A `review` developer task keeps its status. Review it as in Phase 4: from the saved report
   (`<reports_dir>/<id>.md`) and the diff. When the report was never saved, review from the diff and
   the skill's session log in the task's worktree. Only when the review needs a `WHY` answer or a
   rework, run **Re-spawn** for that task. An open role task follows **Re-spawn a role** in `role-briefs.md`.

**Step up to a team.** Do these five steps before **On Invocation**, when the front door sent you here
from `tiny` or `solo`:
1. On the default branch, create and check out `feat/<slug>`, also when there are no edits yet. This
   command prints the default branch, with an `origin/` prefix that you drop:
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/changed-packages.sh" --print-base`
2. Commit the work so far, if any, by explicit path: `git add -- <paths>`, then
   `git commit -m "<msg>" -- <paths>`. When one of these files held the user's own changes, ask first
   whether the commit may include them.
3. After `micro`, `quick` or `feature`, run `state-ops.sh --archive`. It prints the new state path, and
   the session log is beside it. `tiny` and `bug-fix` have no state to archive.
4. Tell the user the branch, the log path and the command `/bf:team --size team <request>`, so that a
   stop before init loses nothing.
5. Go on with **On Invocation**, with `--branch current` at init and **Continuing earlier work** (Phase
   1). Put the findings into the run's `brief`. When a team run moved this work to `solo`, resume that
   run and follow its **Back to a team**. When the work is separate work, step 3 of **Separate work** in
   `${CLAUDE_PLUGIN_ROOT}/skills/team/references/tiny.md` applies, but with `--branch current`.

**Re-spawn.** For a role task, follow **Re-spawn a role** in `role-briefs.md`, and never call
`board.sh recover`. The rest is for a developer task: on resume, for a silent developer, and for a
`review` task that needs a developer. The old worktree still holds the task branch, so a plain
`git checkout` in a new worktree exits 128, and the old work is uncommitted there. For a code task in
the session repo:
1. Stop the old agent when it may still be alive (`TaskStop` with its `assignee` name).
2. Run `board.sh recover <id>`. It commits the tracked and untracked files outside `.bf/` as one rescue
   commit on the task branch, detaches the old worktree's HEAD, and clears the board's `worktree`
   when it named that one. It keeps the old directory, so its ignored files and session log stay.
   No hook runs for the rescue, so a failing hook cannot stop it, and no hook checked that commit.
   The output has `old_worktree`, `wip_commit` (empty when there was nothing to save), `files`,
   `rescue_commits` and `undo_to`. `rescue_commits` lists every rescue commit on the task branch, also
   one from an earlier `recover` when this call saved nothing, and `undo_to` is the parent of the oldest.
   `left_out` lists nested git repos it did not commit. A `blocked` result changed nothing: look at
   that worktree yourself and fix the cause before you spawn. The reasons are `rebase_in_progress`,
   `merge_in_progress`, `unmerged_files`, `held_by_lead_checkout`, `remove_failed`,
   `directory_unreadable` (the path exists but cannot be read) and `directory_missing`.
   For `directory_missing`, git lists the old worktree but its directory looks gone. A moved directory
   or an unmounted volume looks the same as a deleted one. Ask the user one question before you
   go on: was it moved, or is its volume not mounted? If so, stop and let them restore it. Otherwise run
   `board.sh recover <id> --drop-missing`. It drops that one registration, and the branch is free.
   Nothing could be saved, so tell the user in the final report that the old developer's
   uncommitted work is lost.
3. Spawn the new developer with the brief. When `rescue_commits` is not empty, add the text in
   `dev-brief.md` under **Re-spawn with a rescue commit**, with `undo_to` filled in. Add "Continue from
   the commits on your task branch." `board.sh merge` refuses a task branch that still holds a rescue
   commit (`reason` `rescue_commit`, with `commits` and `undo_to`). Send that task back to its
   developer with the same instruction.
   For a `rework` task, add the numbered findings and the command of your rework message. When you no
   longer have them, review the task branch again and write them anew.
   For a `review` task, the brief says the new developer did not write the code. It answers `WHY`
   from the code, the tests and the session log at `<old_worktree>`.

For an other-repo task, `board.sh recover` changes nothing. It returns the recorded `checkout` and
`branch`. In the first round the board records neither, because the lead records them only at review.
Before you spawn, read the `## Target Repos` block of the old developer's session log in the session
repo (`.bf/sessions/`), and record the checkout and branch with
`board.sh set <id> branch=<branch> worktree=<checkout>`. Then fill the brief's recorded values from
the board. When the log has no such block, the old developer never made a checkout. The new developer
starts fresh with the first-round text of `dev-brief.md`. Otherwise it continues in the recorded
checkout (see `dev-brief.md`).

## Phase 0: Prepare

Read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/landscape.md` and follow it. It covers the repos the
work touches and their roles (target, brain, reference), their rule files, and any spec framework
(OpenSpec, Spec Kit, ADRs) the run must follow. It ends with `## Landscape` and `## Approaches` in
`brief`. For a single repo with no framework and no brain, this takes one survey call and two short
sections.

## Phase 1: Interview

Read the input. When it names an issue, a spec or a doc, read it.

**Continuing earlier work.** The input may name an existing branch, a PR, a session log, a design doc
or an earlier run. Then take stock before anything else:
- the branch's diff against `<default_branch>`
- the PR's state and its open comments
- any `.bf/sessions/` logs and their Todo and Backlog blocks

Write `## Starting point` in `brief`: what exists, what works, what is missing, and what is broken.
Build on that branch (`--branch current` at init, after checking it out). The plan covers only the
gap between the starting point and the DoD. Each developer brief carries the starting-point lines its
task touches.

Then interview the user as the product owner. Ask one question per turn, and keep asking until
nothing is unclear about the goal, the scope, the constraints and the acceptance evidence. Technical
choices belong to the lead. Do not ask the user about them. Save each question and answer, and then a
summary, under `## Brainstorm` in `brief`. The heading keeps its name, because Phase 5 (step 4,
review the whole diff) and `poc-run.md` read it. Its content is the interview record.

**Roles.** While you read and interview, name what is unclear. A role joins only for one named gap
that you cannot close with your own reading or one question to the user. Otherwise the run uses
developers only.

| Role | Task (mode, id, model) | Gap that justifies it | Not a gap | Joins |
|---|---|---|---|---|
| Product manager | `product`, `pm<n>`, `opus` | Rules, examples or scope stay unclear after you read the input and asked the direct questions | One missing answer that the user can give | Before the playback. During the build, only when an answer can change the agreed scope |
| Researcher | `research`, `rs<n>`, `opus` | One decision depends on a fact that nobody on the run knows. A security or UX doubt also goes here, as one question | A fact you find in a few reads | Before the playback, when the answer can change the goal, scope or DoD. Between approval and plan, when it changes only the approach or the task split. During the build, for a new unknown |
| QA before code | `qa`, `qa-cases`, `sonnet` | A mistake is costly: data loss, money, access rights, concurrency, a public contract | A local change with clear criteria | Before code |
| QA after merge | `qa`, `qa-check<n>` or `<repo>-qa-check<n>`, `sonnet` | Tasks must work together, or users see the change, and the planned automated tests do not cover that behavior end to end | The planned tests already exercise each outcome item | After merge |

QA uses `opus` for a hard risk such as concurrency or data loss. A **QA check** is a `qa` task whose
id contains `qa-check`. When a role joins, print `<role> joins: <gap>` and ask nothing. The same rule
adds a role later in the run. When the first role joins, read
`${CLAUDE_PLUGIN_ROOT}/skills/team/references/role-briefs.md`. It has the briefs and your steps, and
**Dispatch a role** there is the first one.

## Phase 2: Playback and definition of done

The definition of done (DoD) is the contract for the run. Nothing is reported as done until every
item holds. One playback gate covers the goal, the boundaries and the DoD.

Play back the main goal, the boundaries (what is in and out of scope), the rules and examples that a
product manager returned, if one joined, and the numbered DoD. The DoD names observable product
outcomes first. The process items come after them. When the input already gives a DoD, restate it as
the outcome items. When `has_github` is true, the default process items are these six:
  1. All planned tasks are accepted, and all code is merged into `<feature_branch>`.
  2. The complexity pass (Phase 4.5) has run on each repo, and every accepted finding is fixed or listed as open.
  3. The full test suite and lint pass on `<feature_branch>`.
  4. A PR is open from `<feature_branch>`.
  5. `/bf:review` has run on the PR, and every finding is fixed or answered.
  6. Bot reviewers have had their bounded wait, and every PR comment is resolved through bf:pr-comments.

Phase 4.5 and Phase 5 depend on the process items, so a correction at the playback keeps them.
Without GitHub, drop items 4 to 6 and add: "The final diff passes the lead's review." That leaves
four process items.

Ask one question: approve, or correct. A correction gets a revised playback and the same question.
Save the goal in `brief` as one `Goal: <text>` line, with the boundaries beside it. Save the DoD under
`## Definition of Done`, one `- DoD-<n>: <text>` line per item. Agreeing to a DoD that includes a PR is the user's approval to push and
open it in Phase 5.

## Phase 3: Plan

**Size check.** Do this before you write `plan`, in a `feature` run only. Draft the task split, then
compare it with the size table in the front door. A chain is a set of tasks that wait for each
other. A task that waits for none, and that no task waits for, is a chain of one.

When the table says `team`, go on. Also go on when `brief` has a `- Size check: team` line, because the
user chose the team. Ask nothing in both cases.

When the table says `tiny` or `solo` and there is no such line, a team costs more time than it saves. Move to
`solo` and ask nothing:
1. Tell the user that the work moves to `solo`, with your numbers.
2. Add `- Size check: solo` under `## Decisions` in `brief`.
3. Follow **Solo** in the front door, with the goal and the DoD as the request. Its step 5 adds
   `- Run: finished` when the work ends. Tell the user which process items of the DoD the playbook does
   not cover. Stay on `<feature_branch>`, and answer the playbook's branch question that way. Now this
   session writes the code. There is no Retrospective and no Report, because the team built nothing.

**To a smaller size.** The user wants a started team to become `solo` or `tiny`. Developer work is on
task branches and in other worktrees, so bring it into view first:
1. Stop each running agent with `TaskStop`.
2. For each `in_progress`, `review` or `rework` code task of the session repo, run
   `board.sh recover <id>`. It saves uncommitted files as a commit on the task branch. When it is
   `blocked`, fix the cause as in **Re-spawn**, or leave the work in `old_worktree`. `left_out` stays
   there too. On `no_old_worktree`, the developer may have edits in a worktree that never checked out the
   task branch: look in `git worktree list`. For an other-repo task, find the checkout and the branch as
   **Re-spawn** does.
3. A task has unmerged work when `git log --oneline <feature_branch>..<task branch>` prints a commit, or
   when its work stays in a checkout. Show the user each such task with its branch or path. When a
   session-repo branch has work, ask one question: bring it into `<feature_branch>`, or leave it on its
   branches. Also when nothing is brought in: when the user has uncommitted edits in `root`, ask one
   question before step 4, stash them or include them, because the playbook commits every tracked edit.
   Note a stash under `## Decisions`, and tell the user about it when the work ends.
4. To bring it in, check that `root` is on `<feature_branch>`, then run this for one task after the
   other:
   `git -C "<root>" diff --binary --no-ext-diff --no-color --src-prefix=a/ --dst-prefix=b/ <feature_branch>...<task branch> | git -C "<root>" apply --3way`
   The work arrives as staged edits with no commit. `git merge --squash` refuses the second task, and
   `board.sh merge` refuses a rescue commit. After a conflict, resolve the files and `git add` them
   before the next task. "does not match index" means that the user has edits in that file and nothing
   changed: ask one question.
5. For each open task, also a `todo` one, run `board.sh set <id> status=dropped worktree=`. Add the
   reason, the branch or the path, and "brought in" or "left there" under `## Decisions`. The empty
   `worktree` matters, because `cleanup` removes the recorded worktree of a dropped task.
6. `cleanup` also removes the lead worktree of each other repo. Before it, record the path and the
   `feature_branch` of each such repo under `## Decisions`, because the merged work stays only on that
   branch. Set the size line to `- Size check: solo`, also for `tiny`, and run `board.sh cleanup`. It
   keeps the branch of each dropped task. Tell the user which branches, paths and other repos still hold
   work. The recorded path of another repo is the own checkout of the user, which can be on another
   branch. After `cleanup`, for each such repo that still needs work, run
   `git -C "<path>" worktree add "<run_dir>/solo/<name>" <feature_branch>`. Pass that worktree, not the
   recorded path, as the checkout to continue in. Then go back to **Route** step 6. The request is the
   open part of the goal and the DoD, with those paths and branches. Stay on `<feature_branch>`. When the
   playbook asks about uncommitted changes, keep the work that you brought in.

In a `poc` run there is no git: do steps 1 and 5. In step 6 do only the size line, the cleanup and the
message to the user that the files stay in `poc_dir`. Then finish the POC in `poc_dir` with
`${CLAUDE_PLUGIN_ROOT}/skills/poc/SKILL.md`, because the other playbooks commit. Add `- Run: finished`
when the POC ends.

**Back to a team.** When the user later asks for a team on a run with the solo marker that is not
finished, or agrees to a step up, change the line to `- Size check: team`. The solo run may have built
part of the work, so take stock of the branch as in **Continuing earlier work** (Phase 1), and of each
branch or path that `## Decisions` names as "left there". For each other repo that `## Decisions`
records, run `board.sh repo <name> --path <path>` again, because `cleanup` removed its worktree. Before
it, run `git -C "<path>" worktree remove "<run_dir>/solo/<name>"`, because git refuses a second worktree
on the same branch. Skip that command when there is no such worktree. Plan only the gap. A dropped task
stays dropped. Its open work becomes a new task with a new id, whose brief names the old branch and gives
the command of step 4 above with the worktree of the developer in place of `<root>`, because
`board.sh merge` refuses a rescue commit. When no gap is left, write that in `plan`, register no task,
and run Phase 4.5 and then Phase 5.

Write `plan`: the approach in a few lines, then one entry per task. Each entry has the id, title,
repo, mode, model, dependencies, acceptance criteria, files and the functions it changes, and the gate budget of a `micro` or `quick` task. When a
framework from Phase 0 applies, its documents are the plan, and `plan` maps their items to task ids.

Before the task entries, `plan` has a `## Roles` section. It holds `Developers only: no named gap.` or
one line per role. Copy the lines from `brief` unchanged:
`- Role: <role> (<id>) · gap: <gap> · joins: <before the playback | between approval and plan | before code | during the build | after merge> · scope: <repo name or whole run> · feeds: <DoD items, task ids>`
A role that joined before `plan` existed has only this line and no task entry. `qa-cases` and
`qa-check1` get both.

- **Small tasks.** One task is one reviewable change, one commit-sized idea, that you can review in
  one sitting. Split anything larger.
- **Split by behavior, not by file kind.** A task that changes behavior also owns the doc lines
  that describe that behavior. Do not give the docs to a separate task.
- **Contract first.** When several features need one change of an API contract, make the contract its own
  first task, with placeholders where the code needs them. Then plan one task per feature with
  `--deps` on the contract task, so the features run in parallel. Each one owns its code and its tests.
- **Examples.** For each behavior change, the acceptance criteria hold at least one concrete example
  (input, expected result), read from the product, development and testing views. Cover a view
  yourself when no role does.
- **Gate budget, per `micro` or `quick` task:** how many cycles each review gate of the skill may
  run. One cycle is one scan plus its fix pass. Use 1 by default, because you review every task and the
  whole diff is reviewed again later. Use 3, the skill's own cap, for tricky logic, concurrency, data
  handling or a wide blast radius. The brief carries the number. Every phase still runs.
- **Mode, per task:** the bf skill the developer runs in full, with all its phases, agents and gates.
  - `micro`: a focused local change.
  - `quick`: a change that needs research, a plan and new tests.
  - `bug-fix`: broken behavior with a root cause to find.
  - `research`: one unknown, before the plan or during the build. It writes a report and no code, and
    its findings feed later briefs.
  - `product` and `qa`: role tasks with no branch and no code (Phase 1, **Roles**).
- **Model, per task:** the developer's own model. The skill's nested agents keep their declared
  models. Use `sonnet` by default, the best value for coding. Use `opus` for `bug-fix` and for a task
  with tricky logic, concurrency or a wide blast radius. A role takes its model from the role table.
- **Order and parallel work.** Code tasks may touch the same file when they change different
  functions or hunks. Those run in parallel. Chain tasks through `--deps` only when their hunks or
  functions overlap, or when one task defines a contract that another consumes. Each plan entry names
  the files and the functions it changes, so the overlap check is visible. Each developer rebases on
  `<feature_branch>` and re-runs its tests before `DONE`. The `board.sh merge` conflict path stays the
  backstop. Run at most 4 agents at a time, roles included.
- **Coverage.** Every DoD item maps to tasks or to a lead step in Phase 5. Write the mapping at the
  end of `plan`.
  Write each task as a `### <id>: <title>` heading, with one line `- why: <why the task exists>`
  below it. Under `## Coverage`, write one `DoD-<n>: <task ids, or lead>` line per item. The live
  page reads all three.

The plan belongs to the lead. After `plan` is written, and before any `board.sh add`, send the user a
message with these lines. "The plan is written" does not replace them:
`Roles: <each role and its gap, or "Developers only: no named gap.">`
`Tasks: <id, title and mode of each task, in order, with what each waits for>`
`Developers at a time: <n>`
Then register the tasks with no question. When the plan-gate line in
`brief` is on, ask one question first: approve the plan, or change it. Register each task: `board.sh add <id> --title "<title>" --mode <mode> --model <model> [--deps a,b] [--repo <name>]`.
A task outside the session repo follows the other-repo rules in `landscape.md`.

When QA joined, register its tasks as **Register** under **QA check** in `role-briefs.md` says.

## Phase 4: Run the team

Loop until `board.sh ready` returns no ready task, nothing is running, and each target repo has its
`Complexity pass: <repo> done` line in `brief`. Once the task entries of `plan` are on the board, check
`board.sh status` after each merge or accepted role task: when every task of a target repo except QA checks
is `done` or `dropped`, and `brief` has no `Complexity pass: <repo>` line yet, run Phase 4.5 for that
repo while developers in other repos keep working. The line makes the pass run once per repo, so the
merge of its own fix task does not start it again. A `poc` run has no pass and follows the loop in
`poc-run.md`.

**A QA check waits for the pass.** `board.sh ready` returns a QA check when its dependencies are
finished, which can be before the pass. Do not dispatch it until its repo has the `done` line. A check
with no `--repo` waits for that line from every target repo. When `ready` returns nothing, or only
waiting QA checks, and nothing is running, run Phase 4.5 for each repo with no `done` line. Then call
`ready` again.

**Dispatch.** For each ready task, up to the cap:
1. Code task: `board.sh branch <id>` gives the task `branch`, cut from the tip of `<feature_branch>`.
   A role task (`research`, `product` or `qa`) has no branch.
2. For a developer, fill `${CLAUDE_PLUGIN_ROOT}/skills/team/references/dev-brief.md` for the task, with
   the mode as its skill. Pass only what the task needs, and leave the rest of the feature out. For a
   role, follow **Dispatch a role** in `role-briefs.md`.
3. Spawn one agent per task, all of a batch in one message: name the `agent` value that
   `board.sh add` printed for the task, the task's model, and the filled brief as the prompt. Add
   `isolation: "worktree"` for a code task. The harness gives the developer its own worktree, and the
   agents its skill spawns inherit it.
   Spawns are asynchronous. An agent reports by `SendMessage` or by its hand-back when it ends its
   turn, and both are normal.
4. `board.sh set <id> status=in_progress assignee=<agent name>`.

Start the silent-agent watch from **Parallel Fan-Out** in `plugin-main.md` for each batch, roles
included. An agent that answers with a status is alive, because tasks can take a long time.
Before the lead messages a quiet developer, it reads `board.sh status` and names the phase in its
question. This is a hint only. The `build-state.json` file can lag the real phase, so liveness stays the report or the
answer.

**Keep the watch quiet.** Each extra call can raise a permission prompt. During the watch, make one Bash
call per message. Start a timer as a plain `sleep <seconds>`. Read state only through `board.sh status`, and
write notes with the Edit tool. Use no inline Python and no shell redirect. When the user reports
repeated prompts, show these allow rules for their settings. Never add them yourself:
`Bash(sleep *)` and `Bash(bash *skills/team/scripts/board.sh*)`.

**First status check.** When the first timer of a batch ends, check that each developer started its skill,
also one that is not silent. For `micro` and `quick`, `board.sh status` shows a `phase`. For
`bug-fix`, a `-bug-fix-session-log.md` file is in `<live_worktree>/.bf/sessions/`. For an other-repo task,
`build-state.json` is in the session repo's `.bf/sessions/`. When the record is missing, send the
developer one message: run the skill's Init now, before any further edit. When `live_worktree` of a code task in the
session repo is empty, it has not checked out its task branch, so ask for that first. For a silent developer, this message is
also the status question of the watch. A `poc` task has no such record.

**After a restart.** A session restart stops every agent and every timer, but the board still shows the
tasks as `in_progress`. Do this check before you wait for anything when the session was restarted or
resumed, or when an agent or a timer that you started is no longer there:
1. Send the `assignee` of each `in_progress` and `rework` task one message that asks for one line of
   status. Then start one `sleep 300`.
2. An agent that answers or reports is alive. Leave it, and start the silent-agent watch for it again.
3. When the send fails, or the timer ends with no answer, the agent is dead. Follow **Re-spawn**. It saves the
   uncommitted work in the old worktree. This does not use the one re-spawn of a silent agent.
A `review` task needs no live agent until you have a `WHY` or a rework for it.

**Questions.** The brief pre-answers the routine gates (branch, finalize as `commit only`). Every
other gate of the developer's skill comes to you as a `QUESTION`, including its plan approval. For a
plan, check it against the task's criteria and the scope before you approve it, because a wrong plan
costs a whole skill run. Answer each question yourself from the brief, the plan and the code.
For a hard call, run `/bf:decide`, or `/bf:consilium` for an architectural one. Ask the user only
when the answer would change the DoD or the agreed scope. Pause the tasks it affects, and ask one
question. The other developers keep working. The question waits for the user's answer. Reply to the developer with the answer and the reason. When the answer matters to other
tasks, add it under `## Decisions` in `brief` and to the briefs you have not sent yet.

**Review.** `DONE <id>` arrives by `SendMessage` or as the agent's hand-back when it ends its turn,
and both are normal. Isolated developers sometimes cannot load `SendMessage`. Either way, run
`board.sh set <id> status=review`, then review the work yourself. Do not delegate the review. A role
task follows **Review a role** in `role-briefs.md` in place of steps 1 to 3.
1. Save the report from the `DONE` message to `<reports_dir>/<id>.md`. The lead saves it because the
   report arrives as a message. For a code task, record its worktree:
   `board.sh set <id> worktree=<path>`, and for an other-repo task also `branch=<branch>`. Run
   `board.sh diff <id>`. It writes the whole diff to a file and prints its `path`, `lines` and
   `files`. Read that file with the Read tool up to its last line, `lines`, in parts (`offset`, `limit`)
   when one call does not return all of it. Skip only generated files, such as a lockfile. Give no
   verdict before that. A diff printed in the shell can be cut without notice, so never review from
   one. Open the skill's session log in that worktree and check
   that every phase of the skill ran. A skipped phase is a rework finding, however small the change.
   In micro and quick, the complexity gate does not run under `--team`. A `Team mode:` line under
   `## Decisions` records this, and micro runs the consistency gate in its place. Under
   `--team --rework`, a `Rework mode:` line records one review cycle on the rework diff, and the log
   has no `Team mode:` line. When micro drops the rework path, a `Rework mode dropped` line follows
   the `Rework mode:` line, and Phase 4 of micro then writes a `Team mode:` line. A gate that stopped at the task's gate budget is not a skipped phase.
   Rule on what it left, which the report lists under Notes. All of these are expected.
2. Check every requirement of the task, one by one, against the code and the tests, not against the
   report's claim. That covers the acceptance criteria, the goal, and the decisions and spec lines
   the brief passed on. Run the tests in the worktree when the report's evidence is thin. For a new
   test that guards a fix, you may revert the fix on a scratch copy and confirm the test fails.
3. Check the diff against the `dev`, `testing` and `code-review` conventions, and against the scope.
4. **Challenge each concern.** A concern is a requirement met differently or only in part, a
   `partial` criterion, a review or gate concern the developer declined, or a decision that departs
   from the brief. Do not rule on it yet. When the report already gives the motivation, test that.
   For every concern it leaves open, send the developer one message, `WHY <id>`, with the concerns
   numbered, and ask for the motivation and the evidence behind each. Then test each answer
   against the requirement, the code and the conventions:
   - **Holds:** the requirement is still met in substance, or the requirement itself was wrong. Record
     the reason under `## Decisions` in `brief`. When the requirement was wrong, you may change task
     criteria and briefs, and update the tasks that depend on it. When the change touches the approved
     goal or a DoD item, ask the user one question. Never rewrite the goal or the DoD alone.
   - **Does not hold:** the answer is a preference, a shortcut, or a misread of the brief. It becomes
     a rework finding: redo it as the requirement says.
   When an answer raises a new question, ask one follow-up `WHY`. Then decide.

Then give one verdict:
- **Accept:** `board.sh merge <id>`. When `merged` is true, stop the agent with `TaskStop`. A role
  task ends as **Review a role** in `role-briefs.md` says. When `conflict`
  is true, send the developer the conflicting files, tell it to rebase on `<feature_branch>` and run
  `/bf:micro --team`, and treat this as rework. When `blocked` is true, git refused the merge and
  `conflict` is false. This is not rework and does not raise the rework counter. The merge belongs to
  the lead. Read `detail`, which holds git's message, and fix the cause in the lead's checkout. Ask
  the user one question before you touch the user's own files there. The task stays in `review`.
  Run the merge again once the cause is gone. A `blocked` result with `reason` `merge_in_progress`,
  `rebase_in_progress` or `unmerged_files` means the lead's checkout holds an unfinished operation that
  `board.sh` did not start. It touched nothing. Ask the user one question: the operation is theirs to
  finish or abort. When `merged` is false and `reason` is `rescue_commit`, the task branch still holds
  a commit that `board.sh recover` made, not always the tip. It is neither a conflict nor a block. Send
  the task back to its developer to run `git reset --soft <undo_to>`, with the `undo_to` from the
  result, and commit the work again with hooks on. The reset can also fold real commits made after
  the oldest rescue commit into the staged changes, so the developer commits those again too. This
  does not raise the rework counter.
- **Rework:** send numbered findings, each with the file, the problem and the expected result. Label
  each finding light or full. A finding is full when it changes a contract, data handling or an
  approval boundary. When every finding is light, name `/bf:micro --team --rework` as the command in
  the message. Otherwise name `/bf:micro --team`. Your acceptance review stays the backstop.
  Then `board.sh set <id> status=rework rework=+1`. After the third rework, stop sending it back.
  Re-plan instead: split the task, sharpen the criteria, or re-assign it on `opus`.

**Checkpoint review.** A review of only the finished PR finds problems late. Check after each merge,
and run one per repo when all of these hold: the repo has four or more code tasks in `plan`, at least half of them are merged, at least two
are not dispatched yet, and `brief` has no `Checkpoint review: <repo>` line. A `poc` run has none.
1. Wait while an other-repo `micro` task is `in_progress` or `rework`, for the reason in Phase 4.5. When
   fewer than two tasks are left to dispatch after the wait, skip the checkpoint.
2. Run `/bf:review --skip complexity <base>...<feature_branch>`, with `<base>` and `--root` as in Phase 4.5.
   Select nothing at its fix selection, and decline its offer to post.
3. Put each finding you agree with into the criteria, in `plan`, of a task that is not dispatched yet and
   changes the same code. Skip one that `plan` already has from an interrupted checkpoint. When there is none, add a task as in **Gaps**. Note the reason for each one you reject.
4. Add `- Checkpoint review: <repo> done` under `## Decisions` in `brief`.
The other developers keep working. The review in Phase 5 still runs.

**Gaps.** When review or a report shows that the plan misses something a DoD item needs, add a
task with `board.sh add`, add it to `plan` with a line on why, and log it under `## Decisions` in
`brief`. Tell the user in one line. Do not ask again, because the DoD already covers it. When the new
task changes behavior in the scope of a QA check, also when it comes from a review finding or a bot
comment, update the checks in the same step, as **Tasks added later** in `role-briefs.md` says.

**Requests during the run.** The user can add or change a request from the approved playback until the
`- Run: finished` line. An earlier one is part of the interview. The other developers keep working.
Handle several requests together, so that the plan changes once.
1. **Save.** Add `- R<n>: <request>` under `## Requests` in `brief`. A plain question gets an answer and
   changes nothing, so do not save it. A request to go on without the team, or with a smaller size, is
   not saved: follow **To a smaller size** (Phase 3).
2. **Challenge.** Test it against the goal, the DoD, earlier decisions and the code. Name a conflict, a
   cheaper way, or work that it makes useless. A request with a different goal is a `separate run`: offer
   it after the report, and name it in the report's `Open:` line.
3. **Map.** List the DoD items and the tasks that it affects. Dispatch none of these tasks before step 5
   is done. Ask one question first only when the meaning is unclear, you disagree, merged work would be
   thrown away, or an agreed DoD item would be removed or weakened. Otherwise the request is the approval.
4. **Decide by task state.**

   | State | Action |
   |---|---|
   | `todo` | Update its criteria, files and deps. Drop it when it is obsolete |
   | `in_progress` | Never change its criteria. When the result is still useful, let it finish and add a follow-up task that depends on it. When most of it would be thrown away, stop the developer with `TaskStop`, record its `live_worktree` as `worktree` so that cleanup finds it, then replace the task with a new one. For a stopped other-repo task, record the checkout and branch as **Re-spawn** does, and archive micro's state in the session repo as `landscape.md` does after a merge |
   | `review`, `rework` | Add a small change to its criteria in `plan` and send it as a numbered finding, as in **Rework**, but without `rework=+1`, because it is not the developer's fault. Make a larger one a follow-up task that depends on this task |
   | `done` | Never reopen it. Add a task that redoes it forward. Add a revert task only when the behavior must go away in full and no later merged task built on it: its developer runs `git revert -m 1 <merge commit>` on the new task branch (`result.commit` of that task's `merge` event in `<run_dir>/events.jsonl`). In a `poc` run, a normal `poc` task removes the behavior. Never merge the old branch again, because git takes its commits as merged already. The new behavior gets its own task |
   | `dropped` | Leave it. Add a task with a new id |

5. **Update once.** Change `plan` first, then the board: add the new tasks (each names its `R<n>`), set the
   deps of each task that waited for a task you replace or drop, then drop it. `board.sh ready` counts a
   dropped task as finished, and `set deps=` needs the new task on the board. Then update the coverage
   list, the DoD, the boundaries in `brief` and the QA checks (**Tasks added later** in `role-briefs.md`).
   Give the reason under `## Decisions`. DoD numbers never move. A new item gets the next number, and a
   changed or removed one is `changed at R<n>` in the report. Before Phase 3 registers the task entries,
   change only `plan` (when it is written) and the DoD, and the plan question still comes. When a repo has a
   `Complexity pass: <repo> started` line and gets a new code task, **Reopen** its pass (Phase 4.5). Once
   the PR is open, step 8 of Phase 5 applies.
6. **Tell.** Add `- R<n> result: <what was added, changed, redone, reverted or dropped, or "separate run" or
   "declined">` below the request, tell the user the same in a few lines, and go on. A resumed run finishes
   each `R<n>` with no result. It keeps the tasks that already name that `R<n>`.

Example: `t1` (CSV export) is `done`, and `t2` (document the export) is `todo`. The user says "separate
the columns with semicolons". `t1` stays `done`. The new `t3` changes the separator. `t2` keeps its id, its
criteria name the semicolon, and its deps become `t1,t3`. Result: `R1 result: t3 added, t2 updated, DoD-1 changed`.

## Phase 4.5: Complexity pass

Developers run micro and quick with `--team`, so no task runs the complexity gate. The lead runs it
once per repo, on the whole diff, when every task of that repo except QA checks is `done` or `dropped`.
A `poc` run skips this phase.

Run it with no `--root` (the session repo) only while no other-repo `micro` task is `in_progress` or
`rework`. Those developers keep micro's state in the session repo's `build-state.json`, and
`/bf:review` moves that file aside while it runs. Wait for the task to merge first.

1. Add `Complexity pass: <repo> started` under `## Decisions` in `brief`, unless this is the
   re-check of step 4. Then run
   `/bf:review --focus complexity <base>...<feature_branch>`, where `<base>` is
   `origin/<default_branch>` (or `<default_branch>` when there is no remote). For another repo, add
   `--root <lead worktree>` and use that repo's base and feature branch. At its fix selection, select
   nothing. Decline its offer to post.
2. Triage each finding against the brief, the plan and the `dev` convention. Note the reason for each
   one you reject under `## Decisions` in `brief`.
3. When you accept any, add one task: `board.sh add <repo>-cx<n> --title "Complexity fixes" --mode micro
   --model sonnet [--repo <name>]`, with `<repo>` as a short repo name and `<n>` one more than the number of
   `Complexity pass reopened: <repo>` lines, so `<repo>-cx1` for the first pass. Its acceptance criteria are
   the accepted findings, numbered, each with the file, the problem and the expected result. Dispatch,
   review and merge it as in Phase 4.
4. When a fix task merged, run step 1 once more on the result. When accepted findings remain, do not loop again. List
   them under `## Decisions` as open, and name them in the report's `Open:` line. Two passes is the
   cap per repo, counted again after a reopen.

Then add `Complexity pass: <repo> done` under `## Decisions`, with the open findings or "none".
The complexity-pass item of the DoD then holds for that repo. A task added to the repo later, by
Phase 4 gaps or by Phase 5, goes through the lead's normal review without a new pass. A code task of a
request is the exception. **Reopen.** Replace the `started` line, and the `done` line if there is one, with
one `Complexity pass reopened: <repo> (R<n>)` line. The pass starts again at step 1 when the tasks of the
repo are finished. The Phase 4 loop looks for `Complexity pass: <repo>`, so the reopened line does not match it.

**Unfinished pass.** When you come back to a repo with no `done` line, on a resume or from the loop,
look for the `<repo>-cx<n>` of this pass (step 3) on the board. When it does not exist, start at step 1,
and add the `started` line only when it is missing. When it is `done` or `dropped`, do the re-check of step 4, then add the `done` line.

## Phase 5: Definition of done

Check every DoD item in order, with evidence. A failed item turns into new tasks, and Phase 4 runs again.

1. `board.sh status`: every task is `done` or `dropped`, and each dropped task has a reason under `## Decisions`.
2. Each target repo has a `Complexity pass: <repo> done` line under `## Decisions` (skip in a `poc` run).
3. Run the test and lint commands from `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/detect-stack.sh"` on `<feature_branch>`,
   in the lead's checkout (`root`), and for each other target repo in its lead worktree. Never point them at a
   developer's worktree, because `board.sh merge` removed it.
4. Review the whole diff against `<default_branch>` yourself, checking it against the brainstorm and the DoD.
   List the files with `git diff --stat` first, then read the diff a few files at a time, so no part is cut.
5. PR (when in the DoD): write the PR body with the Write tool to `.bf/tmp/team-pr-body.md`. It
   names each task and the DoD. First commit the files the lead owns in the repo (OpenSpec
   documents, ADRs) by explicit path: `git add -- <paths>`, then `git commit -m "<msg>" -- <paths>`.
   Never use `git add -u` or `git add -A`, because the user's uncommitted files stay uncommitted.
   Print one line, "this pushes `<feature_branch>` and opens a PR", then run
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/finalize-git.sh" --push-only --pr-title "<title>" --pr-body-file .bf/tmp/team-pr-body.md`.
   `--push-only` stages nothing and commits nothing. It still checks the PR, pushes and opens the PR.
6. `/bf:review` (when in the DoD): run `/bf:review --skip complexity` on the PR, because Phase 4.5
   already ran the complexity gate. At its fix selection, select nothing, because
   developers make the fixes. Decline its offer to post. Turn each finding you agree with into a task,
   and note the reason for each one you reject.
7. Bot comments (when in the DoD): run `bash "${CLAUDE_PLUGIN_ROOT}/skills/pr-comments/scripts/wait-for-review.sh" <pr>`.
   Then read `${CLAUDE_PLUGIN_ROOT}/skills/pr-comments/SKILL.md` and follow it inline, with one
   override: in Phase 3, each `accept` or `accept-different` item becomes a developer task through
   Phase 4. Once those tasks are merged, push, then go on to its Phase 4. Its closing gate stays
   with the user, because the replies are public.
8. After any new merge, push it, then re-check items 1, 3, 6 and 7. A late merge can add a QA check. After a
   merge for a request, check every item again, write the PR body file again, and update the PR with
   `gh pr edit <pr> --body-file .bf/tmp/team-pr-body.md`, because `finalize-git.sh` keeps the body of an open PR.

## Retrospective

Once every DoD item holds, read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/retro.md` and follow
it. It writes `retro.md` in the run folder. It files at most one new issue on fxmaxvl/bf and may
comment on matching open issues. Then go to Report.

## Report

When every DoD item holds, and after the retrospective and any issue, add `- Run: finished` under
`## Decisions` in `brief`. Then run `board.sh cleanup` and
then `board.sh prune-harness` as the last actions before the report text. When a QA check ran, first
remove each checkout left under `<run_dir>/qa/`, as **Removal** in `role-briefs.md` says, because
`cleanup` does not know them. `prune-harness` is a dry run that changes nothing. It may list removable
worktrees. Show the list with the ignored paths of each (`ignored`, and `ignored_count` when it is more
than the list). Ask the user one question: which of them to remove. A remove deletes those ignored
files. Write the approved paths, one per line, with the Write tool to `.bf/tmp/prune-approved.txt`
under the run's project root. Then run `board.sh prune-harness --apply < <that file>`. It changes only
the paths in that file. When `brief` has a `- Separate from:` line, now follow step 4 of **Separate
work** in `${CLAUDE_PLUGIN_ROOT}/skills/team/references/tiny.md`. Then report to the user:

```
── bf:team | Done ──────────────────────────────────────

<one line: what was built>
Definition of done:
- DoD-1 <item as approved at the playback>: met, <evidence>
PR: <url or "none">
Issue: <new issue url, commented issue numbers, or "none (<reason>)">
Tasks: <n> accepted, <n> added during the run, <n> dropped, <n> rework rounds
Roles: <role (id): gap, one per role>
Open: <decisions or risks the user should know, or "none">
```

When the user approved a change to a DoD item later, or a request changed it, its line reads
`changed at <step or R<n>>: <new text>`.
Print the `Roles:` line only when a role joined.

## Edge Cases & Errors

| Condition | Handling |
|-----------|----------|
| `Agent` tool missing | Stop: "bf:team needs the `Agent` tool to spawn developers." |
| The system context names no model | Treat it as weaker than opus and ask the same one question. A model outside fable, opus, sonnet and haiku counts as unknown too. |
| The user stops to switch the model | Stop before init. The same command, or `/bf:team` with no arguments for a resumed run that came with no request, starts again after `/model`. |
| `board.sh init` returns `detached_head` | Ask the user to check out a branch, then run init again. |
| Spawn fails with "no space for new pane" | Not an agent failure: lower the parallel cap and spawn the rest in smaller batches. |
| Developer goes silent | Use the silent-agent watch from `plugin-main.md`. Note the time (`date`) when you start each timer. When much more time passed than the timer's length, the machine slept and the agent slept too: start the timer again, and do not count it as silent. Re-spawn once as in **Re-spawn** (stop the old agent, `board.sh recover <id>`, then spawn with the same brief), or re-plan the task. For a silent role, follow **Re-spawn a role** in `role-briefs.md`. |
| The session restarts and the conversation goes on | The agents and timers are gone. Do the check in **After a restart** (Phase 4) before you wait for a report. |
| Developer reports its toplevel is the lead's checkout (code tasks only) | The spawn lost `isolation: "worktree"`. Stop it, and re-spawn with the flag. |
| `board.sh prune-harness` lists worktrees under `.claude/worktrees/` from earlier runs or sessions | Show the removable list with each entry's ignored paths and ask which to remove. Write the approved paths, one per line, with the Write tool to `.bf/tmp/prune-approved.txt` and run `board.sh prune-harness --apply < <that file>`. An entry with `missing: true` has no directory left. `--apply` drops its registration and deletes its branch with `branch -d`. Leave every entry in `kept` alone. Its reason says why: `not_harness` (an approved path that is not a harness worktree this command may touch: gone from git's list, the main checkout, or the worktree it runs in), `recent` (newer than the age limit), `dirty` (changes outside `.bf/`), `unique_commits` (no other branch holds its HEAD), `on_board` (the board records it), `remove_failed` (git could not remove it) or `not_approved` (removable, but not on your list). A `remove_failed` entry needs a look before anything else is removed. |
| `board.sh merge` reports `blocked` | Not a conflict and not rework. Follow the `blocked` step under **Accept**. |
| `board.sh merge` returns `wrong_branch` | The lead's checkout left `<feature_branch>`, for example for separate work in another session. Nothing changed. Ask the user one question before you check it out again. |
| `board.sh merge` reports `reason` `rescue_commit` | The branch holds the commit of `board.sh recover`. Send it back to its developer to undo it. See **Accept**. |
| `board.sh paths` or another command returns `lead_checkout_missing` or `lead_checkout_unreadable` | Follow the resume step (step 5). Ask the user before you run init to adopt. |
| `board.sh init` returns `wrong_checkout` | Follow the `root` note after init (step 5). |
| `board.sh merge` reports `worktree_kept` | The worktree still has uncommitted files. Look at them before anything is discarded. `board.sh cleanup` retries the removal later. |
| The user adds or changes a request mid-run | Follow **Requests during the run** (Phase 4). |
| A question needs the user mid-run | When an answer would change the DoD or the agreed scope, pause the tasks it affects and ask one question. The other developers keep working. |
| The DoD cannot be met (missing access, an external blocker) | Stop dispatching. Run the Retrospective, then report which DoD items hold and which do not, and why. Ask one question on how to go on. When the run later meets the DoD, run the Retrospective again (`retro.md` step 1). |
| `gh` fails or is not signed in when the retro files | Follow `retro.md` step 7. |
| The user declines the retro issue, or the retro finds nothing new | Follow `retro.md` steps 5 and 6. |
| User interrupts or the session ends | Everything durable is in `brief`, `plan`, `board.json` and the worktrees. Run `/bf:team` with no arguments to resume the current run. |
| Developer edits outside its worktree, or a role changes the lead's checkout outside `.bf/` | Reject the task and send it back as rework. Show the user `git status` of the lead's checkout, and ask one question before you discard anything there. |
