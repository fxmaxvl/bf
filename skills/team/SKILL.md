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

You are the front door for any build, fix or refactor request. Work out its kind and its size, and
start a team only when the work really splits. In `tiny` and `solo` this session writes the code. The
rule "the lead writes no code" applies to `team` only.

Print this banner as plain text:

```
── bf:team ─────────────────────────────────────────────
```

**The request** is the input at the end of this file, without `--size`. In every file that you read by
path, the ARGUMENTS placeholder stands for the request. The plugin root variable stays unexpanded
there, so put `${CLAUDE_PLUGIN_ROOT}` in its place, also in commands.

## Route

1. When the request is empty, or only asks to resume, go to **Resume**.
2. Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/team/scripts/board.sh" paths`. When it returns a run that
   **Resume** step 1 would hand to **Team**, that run is unfinished. When the request clearly belongs to it,
   say so, follow **Team** to resume that run, and pass it the request. Otherwise ask one question: add it to
   that run, which does the same, or start separate work. When `board.sh status` shows at least one task and
   every task done or dropped, add a third choice: that run is finished. On that choice, add `- Run: finished`
   under `## Decisions` of its `brief` and go on with the request as separate work. Never add the line
   without that choice, because a run can still be in Phase 5. When this session already leads that run, do
   not resume it, only pass it the request. On any error, go on.
3. Take an explicit size as it is: `--size tiny|solo|team`, or the same choice in plain words. These
   always mean `team`: `--review-plan`, "run this as a team", "team lead with developers", "split this
   across agents", "swarm this feature", "continue this branch as a team", "build a POC with a team".
4. Read the request and at most a few files, only to decide. Pick the kind, and the size when the user
   gave none:

   | Size | When |
   |---|---|
   | `tiny` | The whole change fits in one message |
   | `solo` | One repo, one PR, no real parallel split |
   | `team` | Two or more independent chains of about 100 changed lines each, several repos, or more than one reviewable PR (over about 600 changed lines). Also every POC |

5. Before any edit, print one line with kind, size and reason, and go on without waiting:
   `Fix, solo: one likely cause in one repo. Say "tiny" or "team" to change it.`
   Ask one question in its place only when the kind or the size is really unclear.
6. Go to the section of that size. When the user asks for a larger size later, go to **Step up** and skip
   its question. For a smaller size, keep the edits and go to that section. Before that, stop the agents of a
   started team and set `- Size check: solo` in its `brief`, and archive an unfinished build state with
   `state-ops.sh --archive`.

In `tiny` and `solo`, apply a request that comes during the work at the next step boundary, update the
playbook's plan when there is one, and compare the size again. When it grew, go to **Step up**.

`tiny` and `solo` run no `board.sh init`, model check, landscape survey or brief, and create no
developer worktree.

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
   `phase` is `done`, archive it with `state-ops.sh --archive`. Otherwise ask one question: resume that run, or archive it.
3. Read the playbook and follow it in full, with its own gates. `bug-fix` ends without a commit.
4. Compare the work with the size table after the plan (`quick`, `feature`), after the root cause
   (`bug-fix`) or after the execute phase (`micro`). When it is now `team`, go to **Step up**.
5. When this work continues a run whose `brief` has its size check line (**Resume** step 1), add
   `- Run: finished` under `## Decisions` of that `brief` when the work ends, also after `tiny`. Work for
   another request does not.

`state-ops.sh` means `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh"`.

## Team

Read `${CLAUDE_PLUGIN_ROOT}/skills/team/references/lead.md` and follow it. No other size reads it.
Remember whether the user or the front door chose the size, because the lead's size check depends on it.

## Resume

1. Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/team/scripts/board.sh" paths`. On `no_run`, go to step 2.
   On any other error, follow **Team**, whose resume step handles it. When it returns a run, follow
   **Team**, except in two cases that go to step 2:
   - its `brief` has a `- Size check: solo` or `- Size check: /bf:quick` line, so no team was started
   - its `brief` has a `- Run: finished` line
2. Run `state-ops.sh`. When it returns a run whose `phase` is not `done`, follow **Solo** from step 3 with an
   empty request and the playbook of its `mode`: `micro`, `quick`, or `feature` for `full`.
3. Otherwise ask one question: what is the request? When step 1 found a run with the size check line and
   no `- Run: finished` line, name it and offer to go on with it as `solo`, with the goal and the definition of done from its `brief` as
   the request. More work on a finished run is a new request.

When the user asks for a team on a run with the size check line and no `- Run: finished` line, follow
**Team** and resume it.

## Step up

Stop, say in one line what changed, and keep the edits and the findings. Never step up silently.

**`tiny` to `solo`.** Say it and go on. Ask first only when the user chose `tiny`. Before the playbook starts:
1. When the user has changes of their own, ask whether to stash those files, except a file that `tiny` also
   edited. Do it now, because `git stash` fails after step 2.
2. Run `git add -N -- <new files>` for the files that `tiny` created. The playbook leaves files that are
   untracked at its start out of the change.
3. Add the findings to the request. When the playbook asks about uncommitted changes, answer "keep them in
   scope".

**To `team`.** Ask one question, because a team costs much more. On no, go on in the current size and do not ask again. On yes:
1. On the default branch (`bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/changed-packages.sh" --print-base`, without `origin/`),
   create and check out `feat/<slug>`, also when there are no edits yet.
2. Commit the work so far, if any, by explicit path: `git add -- <paths>`, then `git commit -m "<msg>" -- <paths>`.
   When one of these files held the user's own changes, ask first whether the commit may include them.
3. After `micro`, `quick` or `feature`, run `state-ops.sh --archive`. It prints the new state path, and the
   session log is beside it. `tiny` and `bug-fix` have no state to archive.
4. Tell the user the branch, the log path and the command `/bf:team --size team <request>`, so that a stop
   before init loses nothing.
5. Follow **Team** with `--branch current` at init and its **Continuing earlier work**. Put the
   findings into the run's `brief`. When a team run moved this work to `solo`, resume that run and
   follow its **Back to a team**.

## Edge Cases & Errors

| Condition | Handling |
|-----------|----------|
| `--size` has an unknown value, or `--size tiny` or `solo` comes with `--review-plan`, a team phrase or a POC | Ask one question: which size. |
| The request names another bf skill | Run that skill and stop here. |
| `state-ops.sh` reports `"corrupt": true` | Say that the state is unreadable. Ask one question: archive it, or stop. |

The request:
$ARGUMENTS
