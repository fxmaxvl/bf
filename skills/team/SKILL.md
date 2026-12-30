---
name: team
description: "Use when asked to build, fix or refactor code and no other bf skill is named — 'fix this bug', 'add this feature', 'refactor this function' — or to run work as a team: 'run this as a team', 'team lead with developers', 'split this across agents', 'swarm this feature', 'continue this branch as a team', 'build a POC with a team'. It works out the kind and the size of the request, says its choice in one line and goes on. A tiny change is made in this session. Work for one PR follows the bug-fix, micro, quick or feature playbook. Work that splits, spans repos or is a POC gets a lead, who agrees a definition of done with you and runs developer agents in parallel."
inherit-model: true
disable-model-invocation: false
suggest: true
argument-hint: "<request, issue, branch, PR or spec path> [--size tiny|solo|team] [POC] [definition of done] [--review-plan]"
allowed-tools: Read, Write, Edit, Grep, Glob, Agent, SendMessage, TaskStop, ToolSearch, Skill, Bash(bash *), Bash(git *), Bash(gh *), Bash(sleep *), Bash(mktemp *), mcp__*__jira__*
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first.

You are the front door for any build, fix or refactor request. Work out its kind and its size, and start a team only when
the work really splits. In `tiny` and `solo` this session writes the code. The rule "the lead writes no code" applies to `team` only.

Print this banner as plain text:

```
── bf:team ─────────────────────────────────────────────
```

**The request** is the input at the end of this file, without `--size`. In every file that you read by
path, the ARGUMENTS placeholder stands for the request. The plugin root variable stays unexpanded
there, so put `${CLAUDE_PLUGIN_ROOT}` in its place, also in commands.

## Route

1. When the request is empty, or only asks to resume, also a run by name (`resume <slug>`), go to **Resume**.
2. Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/team/scripts/board.sh" paths`. On any error, go on. A run it
   returns is unfinished when its `brief` has no `- Run: finished` line, with or without the solo marker.
   When this session already leads it, only pass it the request. When the request clearly belongs to it,
   say so, go on with that run as in **Resume**, and pass it the request. Otherwise name its
   `feature_branch` and its open tasks (`board.sh status`), and ask one question with three choices:
   - add the request to that run, which does the same
   - start separate work beside it, as in **Separate work**
   - close that run, then start separate work. Only on this choice, add `- Run: finished` under
     `## Decisions` of its `brief`, because a run can still be in Phase 5. Its branches and worktrees stay.
3. Take an explicit size as it is: `--size tiny|solo|team`, or the same choice in plain words. These
   always mean `team`: `--review-plan`, "run this as a team", "team lead with developers", "split this
   across agents", "swarm this feature", "continue this branch as a team", "build a POC with a team".
4. Read the request and at most a few files, only to decide. Pick the kind first. A request that names a wish but not the
   result ("make it feel nicer") is an unclear idea, however small the code. Then pick the size when the user gave none:

   | Size | When |
   |---|---|
   | `tiny` | The request is clear, and the whole change fits in one message |
   | `solo` | One repo, one PR, no real parallel split. Also every unclear idea, except a POC |
   | `team` | Two or more independent chains of about 100 changed lines each, several repos, or more than one reviewable PR (over about 600 changed lines). Also every POC |

5. Before any edit, print one line with kind, size and reason, and go on without waiting:
   `Fix, solo: one likely cause in one repo. Say "tiny" or "team" to change it.`
   Ask one question in its place only when the kind or the size is really unclear.
6. Go to the section of that size. When the user asks for a larger size later, go to **Step up** and skip
   its question. For a smaller size, keep the edits. When a team run was started, first follow **To a
   smaller size** in the instructions that **Team** names. Then archive an unfinished build state with
   `state-ops.sh --archive`, and go to the section of the new size.

In `tiny` and `solo`, apply a request that comes during the work at the next step boundary, update the
playbook's plan when there is one, and compare the size again. When it grew, go to **Step up**.

`tiny` and `solo` run no `board.sh init`, model check, landscape survey or brief, and create no
developer worktree.

## Separate work

Follow `${CLAUDE_PLUGIN_ROOT}/skills/team/references/tiny.md` under **Separate work**, before the first edit or
init, when the user chose separate work in **Route** step 2.

## Tiny

Read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/tiny.md` and follow it.

## Solo

1. Pick the playbook by kind:

   | Kind | Playbook |
   |---|---|
   | Fix | `${CLAUDE_PLUGIN_ROOT}/skills/bug-fix/SKILL.md` |
   | Small change or refactor | `${CLAUDE_PLUGIN_ROOT}/skills/micro/SKILL.md` |
   | Clear feature | `${CLAUDE_PLUGIN_ROOT}/skills/quick/SKILL.md` |
   | Unclear idea | `${CLAUDE_PLUGIN_ROOT}/skills/feature/SKILL.md` |

2. Before `micro`, check for `.bf/sessions/build-state.json`, because `micro` would resume it. When its
   `phase` is `done`, archive it with `state-ops.sh --archive`. Otherwise ask one question: resume that run
   (**Resume** step 2), or archive it. For another `mode`, see **Edge Cases**.
3. Read the playbook and follow it in full, with its own gates. `bug-fix` ends without a commit. Once the playbook has made
   its state or log, run `bash "${CLAUDE_PLUGIN_ROOT}/skills/team/scripts/board.sh" dashboard` once, give the user the URL
   once, and never stop for a failure. `tiny` opens no page.
4. Compare the work with the size table after the plan (`quick`, `feature`), after the root cause
   (`bug-fix`) or after the execute phase (`micro`). When it is now `team`, go to **Step up**.
5. When this work continues a run whose `brief` has the solo marker (**Resume** step 1), add `- Run: finished` under
   `## Decisions` of that `brief` when the work ends, also after `tiny`. When that `brief` has a `- Separate from:` line, step
   4 of **Separate work** follows. Work for another request adds no line.

`state-ops.sh` means `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh"`.

## Team

Read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/lead.md` and follow it. No other size reads it.
Remember whether the user or the front door chose the size, because the lead's size check depends on it.

## Resume

1. When the request names a run, check that `<slug>/board.json` exists in the folder of the runs (`.bf/team/`
   in the main checkout, `~/.bf/team/` outside git). When it does not, list the runs and ask which one. Then
   write the slug to the file `current` there, which makes it the current run. Run `board.sh paths` as in
   **Route** step 2. On `no_run`, go to step 2. On any other error, follow **Team**, whose resume step
   handles it. When it returns a run, follow **Team**, except in two cases that go to step 2:
   - its `brief` has the **solo marker**, a `- Size check: solo` or `- Size check: /bf:quick` line: this
     session does the work, without a team
   - its `brief` has a `- Run: finished` line

   When that run is not finished, the checkout is not on its `feature_branch` (or it has none) and
   `state-ops.sh` returns other work that is not `done`, step 4 of **Separate work** applies when that work
   ends. For **Team**, first ask which one to resume: separate work goes to step 2.
2. Run `state-ops.sh`. When the user named a run, step 1 asked nothing, and the `idea` of the state is other
   work, ask one question: which to resume. When the run has an `- Archived state:` line, and the user picks
   it or no unfinished state is there, follow step 4 of **Separate work**, then run `state-ops.sh` again. When
   it returns an unfinished run, follow **Solo** from step 3 with the request that came along, if any, and the
   playbook of its `mode`: `micro`, `quick`, or `feature` for `full`. For another `mode`, see **Edge Cases**.
3. When step 1 found a run with the solo marker and no `- Run: finished` line, go on with it as `solo` on its
   `feature_branch`. The request is the goal and the definition of done from its `brief`, plus the request
   that came along. When none came, name the run and offer this first. A run of kind `poc` goes on with
   `${CLAUDE_PLUGIN_ROOT}/skills/poc/SKILL.md` in its `poc_dir` instead, and gets the same `- Run: finished`
   line at its end. Otherwise ask one question: what is the request? More work on a finished run is a new one.

When the user asks for a team on a run with the solo marker and no `- Run: finished` line, follow **Team**
and resume it.

## Step up

Stop, say in one line what changed, and keep the edits and the findings. Never step up silently.

**`tiny` to `solo`.** Follow **Step up to solo** in `${CLAUDE_PLUGIN_ROOT}/skills/team/references/tiny.md`.

**To `team`.** Ask one question, because a team costs much more. On no, go on in the current size and do not
ask again. On yes: follow **Team**, and start with its **Step up to a team**.

## Edge Cases & Errors

| Condition | Handling |
|-----------|----------|
| `--size` has an unknown value, or `--size tiny` or `solo` comes with `--review-plan`, a team phrase or a POC | Ask one question: which size. |
| The request names another bf skill | Run that skill and stop here. |
| The `mode` of the state is not `micro`, `quick` or `full` (`/bf:review` writes `review`) | Never resume it. Ask one question: archive it, or stop. |
| `state-ops.sh` reports `"corrupt": true` | Say that the state is unreadable. Ask one question: archive it, or stop. |

The request:
$ARGUMENTS
