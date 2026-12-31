# bf (Build Feature)

## Why bf?

Most AI coding tools write code first. That works for small tasks. For larger tasks, the skipped design step causes bugs, rework, and scope creep.

bf puts a fixed workflow between you and Claude. It clarifies the idea, writes a spec, and reviews the design for architectural gaps. Then it plans the work as a TDD blueprint, runs the plan, checks that tests and lint pass, and opens the PR. Each step is a checkpoint. Claude continues on its own where it can, and stops for your approval where it matters.

**The result:** less rework, fewer surprises in review, and a written record (spec, plan, todo list) that survives a context reset.

**Three modes:**
- **Full** (new features): brainstorm → spec → design review → research → plan → execute → verify → audit → review → PR
- **Quick** (bug fixes and small changes): refine → research → plan → execute → verify → audit → review → PR
- **Micro** (focused refactors): clarify only if needed, then execute with complexity and quality guards

**One entry point:** `/bf:team <request>` works out the kind and the size of the work, says its choice in one line and goes on. Use `--size tiny|solo|team` to choose the size yourself.
- **`tiny`** (a clear change that fits in one message): this session edits, runs the tests, gets one review and asks before it commits
- **`solo`** (one repo, one PR): this session follows `/bf:bug-fix`, `/bf:micro`, `/bf:quick` or `/bf:feature`. A `solo` fix ends without a commit, as `/bf:bug-fix` does today
- **`team`** (the work splits, spans repos or is a POC): a lead plans the tasks and runs developers in parallel

bf also has a standalone design tool, `/bf:design`, that writes shareable system design documents. Use it before anyone writes code, or when you must align with teammates first.

## What's inside

| Skill | Kind | What it does | When to use |
|---|---|---|---|
| `/bf:feature <idea>` | Workflow | Full brainstorm → spec → design → plan → execute → verify flow with checkpoints | You have a new idea and want to think it through before you touch code |
| `/bf:quick <idea>` | Workflow | refine → research → plan → execute → verify → audit → review → finalize. It skips only brainstorm and design review | You know roughly what to do and want it done |
| `/bf:micro <idea>` | Workflow | Focused refactor with complexity and quality guards | A small, scoped change: one function or one file to clean up |
| `/bf:bug-fix <symptoms>` | Workflow | Parallel root-cause hunt, then a decide-gated diagnosis and fix. It asks you nothing, except to stop before an out-of-repo or destructive fix | Something is broken and you want a fast, autonomous fix |
| `/bf:bug-hunt [--lenses …] [--repro] [path \| --repo \| --pr <n>]` | Workflow | Runs isolated hunter agents in parallel, one bug-class lens each, and removes duplicate findings. Independent verifiers confirm or reject each finding. An analyst then groups the survivors by root cause and gives a fix order. You can pass the findings you pick to `/bf:bug-fix` or `/bf:gh`. It only reviews and never edits code | You want a deep sweep for runtime bugs, not conventions, in a branch, a PR, a path, or the whole repo |
| `/bf:poc <idea>` | Workflow | Interview and brainstorm → coherence-checked brief → fast build under dev conventions → smoke run → code/brief sync check. It uses no git and logs every decision in a `BRIEF.md` ADR log | You want to prove an idea fast, and keep the decisions in case it becomes the real thing |
| `/bf:team <request \| branch \| PR> [--size tiny\|solo\|team] [POC] [definition of done] [--review-plan]` | Workflow | Takes any build, fix or refactor request and picks the size: `tiny`, `solo` or `team`. A `solo` fix ends without a commit, as `/bf:bug-fix` does. When the work grows, it stops, says what changed and moves up with the edits kept. It asks first when the next size is `team`, or when you chose `tiny` yourself. A team that becomes smaller shows you the unmerged work of its developers first. Separate work that starts on the branch of an unfinished run gets its own branch from the default branch. In `team`, a lead maps the repos, any knowledge repo and spec framework (such as OpenSpec), agrees a definition of done with you and plans small tasks. When the work is too small for a team and you did not ask for one, it moves to `solo`. It runs developer agents in parallel worktrees, each running a real bf skill. It answers their questions and reviews every task itself before it merges. It reports when the definition of done holds. A request that you add during a run is challenged by the lead and fitted into the plan by the state of each affected task, and a merged task is never reopened. A run started in a linked worktree uses that worktree as the lead's checkout. A resumed run saves a stopped developer's uncommitted work in a rescue commit before it spawns a new one, asks you first when an old worktree directory looks gone, and a rework in another repo continues in the recorded checkout. The final push never commits your own uncommitted files. The lead runs on your session's model and warns when it is weaker than opus. At the end it writes a retrospective and, with your OK, files at most one new deduplicated improvement issue on fxmaxvl/bf and may comment on matching open issues. The lead can add a product manager, a researcher or QA when a named gap needs one. It picks them itself and asks for no extra approval. QA checks the merged result and fixes nothing. The lead writes no code, in `team` only. A live page opens in your browser when a run starts, and when `solo` work starts. It shows the steps, the tasks, the definition of done and any question that waits for you. For `solo` work it shows the phases of the playbook, the to-do items of the plan and the commits of the branch, and a wait for your OK shows as a question. It stops by itself when nobody watches or all work ends. Set `BF_TEAM_DASHBOARD=off` to turn it off. | You want one command for any change, or a feature is big enough to split across several developers |
| `/bf:autopilot [skill] <args>` | Workflow | Runs a core bf workflow (feature, quick, micro, review, design) from start to end. It answers every decision the wrapped workflow would ask you. Setup collisions still ask you | You want to stay hands-off while the decide oracle makes every decision |
| `/bf:decide <question>` | Oracle | One decisive verdict with a rationale. It weighs the options, picks one, and cites evidence | You need a quick call on one thing and trust a single opinion |
| `/bf:brainstorm <idea \| --continue <note>>` | Utility | Thinks a raw idea through with you, technical or not. It clarifies the idea one question at a time, offers directions that really differ, challenges your favourite, and asks before it runs `/bf:research` on a fact the choice depends on. It saves a short idea note and builds nothing | You have an idea, not yet a question or a plan, and want a partner to think with |
| `/bf:discuss <question>` | Oracle | Open dialogue to explore a question before you commit to a direction | You are not ready to decide yet and want to think out loud first |
| `/bf:consilium <question>` | Oracle | 3-critic council: one critic answers, two challenge it from opposite angles, and the majority wins | The decision is high-stakes or contested, and one opinion is not enough |
| `/bf:design <idea>` | Utility | Shareable system-design doc with diagrams, made through interactive Q&A | You need a design artifact on its own, with no git or PR |
| `/bf:visualize <doc>` | Utility | Turns an arch-audit or design doc into an interactive LikeC4 drill-down (context → container → component, plus request-flow views) in one local HTML file | You want to explore a system's structure instead of reading about it |
| `/bf:adr-writer [title]` | Utility | Drafts a numbered ADR through interactive Q&A. The ADR cites only tracked source files | You need to record an architecture decision as a real project doc |
| `/bf:review [--focus <lens>] [PR# \| files]` | Utility | Code review against bf conventions and the complexity gate. `--focus`, or a request for one angle, runs only the checks of that lens | Before you merge, or any time you want a second reviewer |
| `/bf:coherence [scope]` | Utility | Checks whether a change left the code it touched coherent, against the breakage kinds in the guidelines | Right after you edit existing code. It is the fast counterpart to `/bf:review` |
| `/bf:walkthrough [scope]` | Utility | Guided read of a finished change. It tours the hunks that carried a decision, one at a time, and collects your comments | Right after a build, while you still remember why you did it that way |
| `/bf:arch-audit [scope]` | Utility | Descends a repo layer by layer, one round per build unit, and writes a nested document that describes every layer and its structural problems | You need to understand how an existing system is built, or where its bottlenecks are |
| `/bf:refactor-scout [scan] [--only crapper\|dryer] [--mutate] [path] \| plan <id> \| plan all \| plan <id> <id>... \| check <id>` | Utility | Measures a repo or module with crapper and dryer (mutator with `--mutate`). It groups the candidates by metric and ranks each group by score × git churn. `plan` finds the similar cases, designs options and challenges them, and hands one to `/bf:micro` or `/bf:feature` with a measurable definition of done. `plan all` and `plan <id> <id>...` write one batch plan with options for each candidate, and list the candidates to accept as they are. `check` re-runs the tool and says PASS or FAIL. It never edits code | You have no task yet and want to know what to refactor first, and how to prove the refactor worked |
| `/bf:pr-comments [pr]` | Utility | Triages PR review feedback on its merits. For each comment, it fixes the whole class of problem the comment points at, argues back, or defers. It posts replies and resolutions as one approved batch | A PR has review comments from people or bots, and you want them judged rather than obeyed |
| `/bf:cross-agent [--run <agent>] [--read-only] <skill> [args]` | Utility | Packs a bf skill for another coding agent. The bundle holds the skill's referenced docs and scripts, the resolved conventions, a preamble that maps Claude Code tools to the other harness, and a brief with this conversation's context. `--run codex` starts it and brings the result back | You want Codex or another agent to run a bf skill such as `bug-hunt` or `review`. Claude also picks it up from intent alone, e.g. "have codex review this branch" |
| `/bf:gh` | Utility | Creates, picks, or verifies a GitHub issue. Verify checks each item of an issue against the code again and hands off the items that are still open | You start work from an issue tracker, or want to check whether an old issue is still real |
| `/bf:jira` | Utility | Picks a Jira ticket and starts a workflow | You start work from Jira |
| `/bf:write-skill [name]` | Utility | Writes a new bf-style skill from scratch | You want to extend bf with a new skill |
| `/bf:onboard-skill <url> <instructions>` | Utility | Fetches an external skill, analyzes what to port, adapts it to bf conventions, and hands it to bf:write-skill | You want to take a skill from another plugin and adapt it for bf |
| `/bf:kit <purpose>` | Utility | Builds a standalone, git-initialized plugin, a "kit", for one domain. It interviews you for its main context, ingests your materials, agrees a skill roster with you, and drafts the skills you pick. It ships `write-skill`, `adopt-skill` and `update-context`, so the kit can grow on its own | You want a separate plugin for a course, a role, or a recurring kind of work (for example, a CTO-course kit) instead of more skills in bf |
| `/bf:self-audit [scope]` | Utility | Sweeps every skill, script, and convention for drift, stale references, and token waste, then files the findings as GitHub issues | You want to know what has decayed in the plugin itself. It pairs with `/bf:self-heal`, which fixes what it files |
| `/bf:self-heal [top N \| ids]` | Utility | Harvests the plugin's own open issues, scores them on token frugality, quality, and speed, argues for the top 3, fixes them, and ships one PR | The backlog has collected skill-improvement suggestions and you want the best three fixed in one pass |
| `/bf:scan-conventions [task]` | Utility | Discovers user-defined custom conventions and keeps the ones that apply to the current task | Before you act on a task where project or user convention files outside the predefined set might apply |
| `/bf:typesafe [status \| on \| off]` | Utility | Opt-in TypeSafe (System One / Jev) boosting. It checks your API key with a live smoke call, then sets one flag in `~/.bf/config.json` | You want typed model judgments in the places where bf now guesses with regex. It is optional, and bf behaves the same without it |
| `/bf:setup [core \| status]` | Utility | Checks the tools bf uses, lists the exact install commands, and installs the missing ones after one confirmation. `core` installs only the required tools. `status` changes nothing | First run on a new machine, or when a skill reports a missing tool |
| `/bf:session-summary` | Utility | Summary of what happened this session | At the end of a work session, to record what changed and why |
| `/bf:gather <feature or PRD>` | Utility | Iterative requirements gathering and versioned PRD distillation across sessions | You have a vague PRD and must track open questions, scope a POC, and build a versioned source of truth |
| `/bf:research [--deep] [--no-codex] [--format "<sections>"] [--continue <report>] <topic>` | Utility | Decision-oriented researcher. It clarifies usecase → issue → focus, splits the question, collects cited evidence, closes gaps and conflicts, verifies the key claims, and writes an Options + Recommendation report. `--deep` runs the same phases on a bigger budget, with parallel researchers and more rounds. By default, part of the deep web research goes to Codex (GPT Astra) as a second opinion, which sends those questions to OpenAI. `--no-codex` keeps it on Claude only. `--continue` adds a follow-up to a saved report | You need prior art, a library comparison, or decision support before you build, and want a cited report saved to `.bf/research/` |
| `/bf:essence [top N] <doc>` | Utility | One Essentialism pass over a finished research report, PRD or spec. It locks one essential intent with you, keeps at most N vital directions (default 3), and carries hard constraints through. It parks the rest with a reason, in a distilled copy | A doc has become noisy and you want only the directions that matter before you build from it |
| `/bf:plain <file \| text> [strict \| flavored \| detect]` | Utility | Rewrites existing prose into plain technical English (ASD-STE100) under the `prose` convention. It uses short active sentences and removes marketing words and em dashes. Code and identifiers stay untouched. With `detect`, it names each slop pattern and quotes the line, and it edits nothing | A README, PR description, or error message reads like AI slop and you want it plain |
| `/bf:teach <topic>` | Utility | Stateful tutor across sessions: mission-based HTML lessons, reference docs, learning records, resources, and a glossary in a workspace per topic. An optional learning profile adapts how lessons are delivered | You want to study a topic over time rather than get a one-off explanation |
| `/bf:onboard-project-brief [path]` | Utility | One-page orientation to the repo in one cheap pass, with no questions. It covers what the repo does, its main blocks, stack, glossary, key commands, and where to look first, and writes to `.bf/onboard-brief/` | You want the gist of a project fast, before you decide whether you need the full course |
| `/bf:onboard-project [role or first task]` | Utility | Surveys the repo and generates a complete bf:teach onboarding course in one run. It covers purpose, domain, architecture, stack, running it locally, data, APIs, dependencies, config, testing, delivery, ops, workflow, and a first task | You just joined a project and want the whole codebase taught from start to end, then continued with `/bf:teach` |
| `/bf:session-lesson [optional focus]` | Utility | Mines this session for study topics, such as tech or your own repeated English mistakes, and writes one bf:teach lesson with a cheat sheet | At the end of a work session, to keep what it taught you |

## Workflow scenarios

The table above lists what each skill does on its own. In practice you chain them: the output of
one skill is the input of the next. Every arrow below is a real handoff. Each skill either offers the
next step, or writes an artifact that the next skill reads. You type each command. Nothing chains
silently.

### Ship a feature from a vague idea

```text
/bf:research <topic>       cited Options + Recommendation report in .bf/research/
/bf:consilium <question>   3-critic council settles the contested call the report surfaced
/bf:feature <idea>         brainstorm → spec → review-design → research → plan → [you approve]
                           → execute → verify → audit stack → review → commit, push, PR
/bf:walkthrough            tour the hunks that carried a decision, while you still remember why
```

Use `/bf:decide` instead of `/bf:consilium` when one opinion is enough. Skip research when you
already know the prior art.

### Align on requirements before anyone writes code

```text
/bf:gather <PRD or idea>   versioned requirements doc, open questions tracked across sessions
/bf:design <feature>       shareable system-design doc with diagrams (no git, no PR)
/bf:visualize <design-doc> optional: interactive drill-down to show the team
/bf:feature <feature>      builds from the settled docs instead of brainstorming from scratch
```

Choose this when other people must agree first, or when the idea spans more than one session. If you
start from a raw idea, use `/bf:brainstorm`, then pass its idea note to `/bf:feature`. To settle one
question, use `/bf:discuss`.

### Understand an unfamiliar codebase and draw it

```text
/bf:arch-audit [scope]     layer-by-layer document of every build unit, plus structural findings
/bf:visualize <audit-doc>  LikeC4 drill-down (context → container → component), one local HTML file
/bf:adr-writer <title>     record a decision the audit exposed, citing only tracked files
/bf:refactor-scout [path]  measure a module with crapper and dryer, ranked by score × churn
/bf:feature <finding>      act on the finding worth fixing first
```

arch-audit never edits code, so findings stay comparable. If the goal is to learn the repo rather than
judge it, use `/bf:onboard-project` instead.

### Join a new project (or onboard a teammate)

```text
/bf:onboard-project-brief [path]           step 0: a one-page brief, no questions
/bf:onboard-project <role or first task>   full course: domain, architecture, stack, run locally, ops…
/bf:teach <slug>                           continue the course: questions, deeper lessons, glossary
/bf:session-lesson                         after a real work session, turn what it taught into a lesson
```

Hand a teammate the generated workspace. `/bf:teach` picks up from there. For a single topic rather
than a whole repo, start with `/bf:teach <topic>`.

### Fix a regression

```text
/bf:bug-fix <symptoms>     parallel root-cause hunt → decide-gated fix → sibling sweep, no prompts
/bf:coherence              did the fix leave the code it touched coherent?
/bf:review                 full pre-merge review; then commit and open the PR yourself
```

bug-fix stops at a summary and does not commit. If you prefer to steer each phase and have the PR opened
for you, use `/bf:quick <fix>`.

### Work through PR review feedback

```text
/bf:review --focus security <PR#>   optional: your own focused pass before reviewers arrive
/bf:pr-comments <PR#>               judge every comment: fix the whole class, argue back, or defer.
                                    Contested ones escalate to the council. One approved batch.
/bf:gh                              file the deferred items as an issue so they aren't lost
```

Use this when comments come from people or bots and some of them are wrong. A blind fix of every
comment costs more than a triage.

### Prove an idea before committing to it

```text
/bf:poc <idea>             interview → brief → smallest working build → smoke run; no git
/bf:feature <BRIEF.md>     graduate it: the brief seeds the real feature
```

Choose this over `/bf:feature` when the question is "can this work at all?" rather than "how should
we build it?".

### Pick up a stale issue

```text
/bf:gh                     pick an issue, or verify one: re-checks each item against the code
                           → hands only the still-open items to /bf:quick or /bf:feature
/bf:walkthrough            read back what changed before you merge
```

Verify first when the issue is old, because some items are often already fixed. For a one-file
cleanup that does not need an issue, `/bf:micro <change>` runs refactor → guards → PR.

### Keep the plugin healthy

```text
/bf:session-summary        end of session; optionally files skill-improvement suggestions as an issue
/bf:self-audit             sweep skills, scripts and conventions for drift; file findings as issues
/bf:self-heal              score the backlog, argue for the top 3, fix them, ship one PR
```

Run self-audit on a schedule and self-heal whenever the backlog grows. Extending bf is a different
job: use `/bf:write-skill` or `/bf:onboard-skill <url>`.

### Build your own plugin for a domain

```text
/bf:kit <what it's for>          interview → your materials → skill roster → drafted skills, as a
                                 standalone, git-initialised plugin outside bf
/<kit>:update-context <change>   refine its context, or add notes, docs and URLs to its knowledge
/<kit>:write-skill               no argument: draft the next skill from the kit's BACKLOG.md
/<kit>:adopt-skill <url | path>  pull an existing skill into the kit and adapt it
```

Choose this when the skills serve a subject, such as a course, a role or a recurring kind of
work, rather than bf itself. Afterwards the kit grows on its own, so extend it with its own skills,
not with `/bf:kit`.

### Hands-off

Any of `feature`, `quick`, `micro`, `review` or `design` can run under `/bf:autopilot`, for example
`/bf:autopilot quick fix the flaky retry test`. The decide and consilium oracles answer every question the
workflow would ask you. You read the decisions in the session log afterwards.

## Getting started

### Add the marketplace

Register the `bf` marketplace with Claude Code (one-time setup):

```shell
/plugin marketplace add fxmaxvl/bf
```

### Install

```shell
/plugin install bf@fxmaxvl
```

Then run `/reload-plugins` to activate it.

### Run /bf:setup

```shell
/bf:setup
```

The skill checks `git`, `jq`, `gh` and `python3`, plus the optional tools. Those are `curl` for TypeSafe boosting, `node`, `npm` and `likec4` for `/bf:visualize`, and Python 3.11 or newer with `crapper`, `dryer` and `mutator` for the measured gate. It prints one table, lists every install command, and asks one question. After you confirm, it installs what is missing with brew on macOS or apt on Linux. Git tools go under `~/.bf/tools`. It never runs `curl | bash`: with no brew on macOS, it prints the brew install line for you to run. `/bf:setup core` installs only the required tools. `/bf:setup status` changes nothing. A second run installs nothing that is already there.

### Stay up to date

**Turn on auto-update (recommended).** Claude Code refreshes marketplaces that have auto-update
enabled shortly after the first message of a session, and installs any new plugin version it finds.
Auto-update is off by default for third-party marketplaces like this one. No manifest field can
switch it on for you, so each user enables it once:

> `/plugin` → **Marketplaces** → select `fxmaxvl` → **Enable auto-update**

Administrators can set it for a whole fleet instead, with `"autoUpdate": true` on the
`extraKnownMarketplaces` entry in managed settings.

**Update by hand.** Without auto-update, pull new versions yourself:

```shell
/plugin marketplace update fxmaxvl      # refresh the catalog, in a session
claude plugin update bf@fxmaxvl         # update the plugin, from a shell
```

Claude Code installs a new copy only when the plugin version changes, so `bf` bumps `version` in
`.claude-plugin/plugin.json` on every release.

### Uninstall

```shell
/plugin uninstall bf@fxmaxvl
```

### Test locally without installing

```shell
claude --plugin-dir ./path/to/bf
```

## Conventions

The `conventions/` directory contains language- and action-specific guidelines Claude reads before acting:

- `guidelines.md`: behavioral guardrails. Unconditional, applies to every phase of every skill
- `prose.md`: plain technical English (ASD-STE100) for all prose bf writes for people. Unconditional. Excludes code and model-facing files
- `dev.md`: writing and modifying code
- `testing.md`: writing and modifying tests
- `git.md`: commit messages (Conventional Commits)
- `architecture.md`: architectural decisions
- `code-review.md`: reviewing code
- `typescript.md`: TypeScript/JavaScript specifics
- `python.md`: Python specifics
- `verification.md`: evidence rules the decide and discuss oracles run on
- `reuse.md`: reuse-first lookup order (repo, standard library, declared dependencies, org, community) before writing utility code

**Overriding conventions:** bf supports a 3-level lookup for each convention file. The first match wins and fully replaces the plugin default:

1. `<project_root>/.bf/conventions/<name>.md`: project-local override
2. `~/.bf/conventions/<name>.md`: user-global override
3. Plugin default (bundled in `conventions/`)

To override a convention, create the `.bf/conventions/` directory in the right location and add files with the same names as above (for example, `dev.md`, `git.md`). A matching file fully replaces the plugin default. There is no merging.

## Prose hooks

bf ships six prose hooks in `hooks/hooks.json`. They check the text bf writes for three hard markers: the em dash, the semicolon, and the contraction. The lint script is `skills/plain/scripts/prose-lint.sh`, and it reads its rules from the `prose-lint` block of the resolved `prose.md`. The lint also reports soft pattern findings, such as banned words and weasel phrases. These never block.

| Hook | What it checks |
|------|----------------|
| SessionStart (`compact`) | Returns the Self-lint section of `prose.md` after context compaction. |
| PostToolUse (`Write`, `Edit`) | Lints the new text of a prose file (`.md`, `.markdown`, `.txt`) and the comments of a code file (`.sh`, `.py`, `.ts`, `.js`). Adds a note on a hard marker. It skips `SKILL.md`, `CLAUDE.md`, `AGENTS.md`, and every path under `conventions/`, `agents/`, `references/` and `.claude/` in the repo. A file outside any repo is matched on its full path. |
| PreToolUse (`Bash`) | Lints plain quoted text in `git commit`, `gh pr create`, and `finalize-git.sh`. Adds a note on a hard marker. |
| Stop | Lints the last reply and records the result. Sends nothing. |
| UserPromptSubmit | Shows the recorded result of the last reply in one line, once. |
| SubagentStop | Blocks a sub-agent whose final text has a hard marker, and asks it to fix the text. |

Only SubagentStop can block. It blocks only when the resolved `prose.md` has a `prose-lint` block. Every other hook adds a note or does nothing, and every hook ends with exit 0 when it fails.

To turn off the prose hooks, set `BF_PROSE_HOOK` to `off` in the `env` block of a settings file:

```json
{ "env": { "BF_PROSE_HOOK": "off" } }
```

This does not turn off the lint that `bf:plain` runs.

Limits:

- The hooks run in every session where bf is on, in any repo, also when no bf skill is active.
- SubagentStop fires for every sub-agent, including Explore and agents from other plugins. The reference also says it fires for internal agents such as /btw side questions. A hit costs one extra turn.
- Commit and PR text from a heredoc, `-F`, or `--body-file` is not linted. This includes the default Claude Code commit form. The hook lints the other plain values of the same command.
- The commit and PR note arrives before the command runs. If the command runs, fix the text after it with `gh pr edit`, or with `git commit --amend`. Before you amend, check that the commit exists and is not pushed.
- `.bf/` artifacts written through `write-block.sh` are not linted, because they are Bash calls.
- When git finds no repo for a file, or git fails, the skip list matches the full path. Then a file under any parent directory named `conventions`, `agents` or `references` is skipped, and gets no note.
- Unverified: a team agent that sends its report through `SendMessage` may fire SubagentStop with only a short closing line. Then the hook lints the closing line and not the report.

## Team question hook

The UserPromptSubmit and PostToolUse (`AskUserQuestion`) hook `hooks/team-question-clear.sh` clears the open question that the live page of a `/bf:team` run shows, once you answer. It ignores reports from agents and other sessions. It runs `board.sh step --ask ''` and does nothing when the run asked no question. It exits 0 on every path. To turn the page off, and with it the hook's effect, set `BF_TEAM_DASHBOARD` to `off` in the `env` block of a settings file.

## Remote-state hook

The PreToolUse (`Bash`) hook `hooks/remote-state-pre-bash.sh` runs before `git push`, `gh pr edit` and `gh pr merge`. It adds a note that tells the model to run `git fetch` and check the PR state first. A push to a merged or closed PR strands its commits. The hook only adds a note, and never blocks or approves the command. `finalize-git.sh` makes this check itself, so its calls get no note. To turn it off, set `BF_REMOTE_HOOK` to `off` in the `env` block of a settings file.

## Dependency index hook

The SessionStart hook `hooks/deps-index.sh` runs on `startup`, `resume` and `clear`. It starts a background build of `.bf/cache/deps.json` and returns at once. The file lists the declared dependencies of each tracked manifest, such as `package.json`, `BUILD.bazel`, `pom.xml`, `pyproject.toml`, `go.mod` and `Cargo.toml`. The L3 step of the reuse lookup runs `hooks/deps-index.sh read <package dir>`. That call rebuilds any stale entry first. L3 then reads one index file in place of up to three manifests.

The hook writes into the repo of the session. It creates `.bf/cache/` and puts a `.gitignore` in it, so the index stays untracked. Only tracked manifests count. A new manifest counts once it is staged. The Bazel parser keeps external labels only, and the other parsers read the common layouts and skip the rest. The hook indexes only the repo of the session directory. A different git worktree has its own `.bf/cache/`, so the first `read` there builds the whole index in the foreground. To turn the hook and the `read` mode off, set `BF_DEPS_HOOK` to `off` in the `env` block of a settings file.

## Skill-suggestion hook

The Stop hook `hooks/skill-suggest-stop.sh` runs after a reply. It shows one line that names the bf skill that fits your likely next step. An example is `Tip: /bf:research fits this. Use it when the user says 'research X', 'prior art'.` The line comes from the skill description. The hook sends no message to the model, so it costs no Claude tokens and never adds a Claude turn. It exits 0 on every path.

The hook stays silent when:

- `BF_SUGGEST_HOOK` is `off`.
- The turn belongs to a sub-agent, or the Stop hook is already active.
- The reply holds a bf banner, or a bf skill ran in your last few prompts. The hook reads the session transcript to check. A `/clear` ends the look-back.
- No skill fits with enough confidence.
- The hook already showed the same skill in this session.

How it decides:

1. The hook reads the skill descriptions. A skill that sets `suggest: false` in its frontmatter is never named. Nine maintainer skills opt out this way.
2. It asks the TypeSafe model (see below) whether a skill would help, and which one. The model sees the end of the reply and the start of your last prompt. Its answer must pass a confidence bar.
3. When TypeSafe is off or fails, the hook uses a keyword check. A skill wins when enough of its quoted trigger phrases occur in the text. A tie with another skill gives no tip.

A TypeSafe call sends text to an outside API, so read the TypeSafe section before you turn boosting on. Without boosting, only the keyword check runs and no text leaves the machine. The confidence bars and the text lengths are constants at the top of the hook file. The look-back size is in `hooks/transcript-lib.sh`, and the time budget is in `hooks/tip-lib.sh`.

Each decision that reached a judgment writes one JSON line to `~/.bf/suggest/log.jsonl`. The fields are `time`, `repo`, `skill`, `confidence`, `source` (`typesafe` or `keyword`), `shown` and `reply_words`. The `skill` field holds the chosen skill, from TypeSafe or from the keyword check, when it is a catalog skill, even if the tip was not shown, and `none` otherwise. The `reply_words` field holds the most frequent words of the reply. The log holds no sentence of the reply or of your prompt. The directory is private to your user, and the file rotates to `log.jsonl.1` at a size limit. Nothing reads the log automatically. It exists so you can see how often the hook is right.

To turn the hook off, set `BF_SUGGEST_HOOK` to `off` in the `env` block of a settings file.

### Show the tip in your status line

Claude Code shows the tip as a dim line under the reply, and that line is easy to miss. The hook also writes the tip text to `~/.bf/suggest/tip/<session id>`, and the UserPromptSubmit hook `hooks/skill-suggest-prompt.sh` deletes that file when you send the next prompt. So a status line that reads the file shows the tip from the end of the reply until your next prompt. The grammar tip hook below uses the same form with the root `~/.bf/grammar`. The session id in the file name keeps only letters, digits, `_` and `-`.

A plugin cannot change your status line, so add these lines to your status line script. The script gets the status line JSON in `$input` and prints `$output`:

```sh
sid=$(printf '%s' "$input" | jq -r '.session_id // empty' | tr -cd 'A-Za-z0-9_-')
for tip_file in "$HOME/.bf/suggest/tip/$sid" "$HOME/.bf/grammar/tip/$sid"; do
  if [ -n "$sid" ] && [ -f "$tip_file" ]; then
    output="$output\n\033[33m$(tr -d '\\' < "$tip_file")\033[0m"
  fi
done
```

The snippet puts each tip on its own line in yellow. It removes backslashes from the tip, so `printf '%b'` cannot read them as escapes.

## English grammar tip hook

The Stop hook `hooks/grammar-tip-stop.sh` checks your last prompt for one English grammar mistake and shows it as a tip, for example `English: did not went -> did not go: go is the base form after did not`. The hook is off by default. To turn it on, set `BF_GRAMMAR_HOOK` to `on` in the `env` block of a settings file. Any other value leaves it off.

The hook adds no Claude turn and never blocks a reply. It stays silent when:

- the switch is not `on`, the turn belongs to a sub-agent, or a Stop hook is already active.
- the prompt has fewer words than the minimum after the hook removes wrapper tags, system reminders and pasted-text placeholders. For a slash command, only the arguments count.
- the hook already checked the same prompt in this session.
- TypeSafe is on and judges the text clean.
- the TypeSafe helper has a fault other than being off or unavailable, or its answer has no score.
- the model finds nothing, finds only a mistake in spelling, punctuation or chat style, or does not reply in time.
- the text is not English.
- the model reply is not one line with an arrow that fits the character limit.

The hook decides in three steps:

1. It reads the last prompt from the transcript and strips it. A hash of the stripped text stops a second check of the same prompt.
2. When the TypeSafe helper answers, it scores the text on one question. A score under the bar ends the check. The model call runs when the score reaches the bar, or when the helper is off or unavailable. Any other helper fault ends the check. Read the TypeSafe section before you turn boosting on.
3. It runs `claude -p` with a small model and a time limit. It accepts the reply only when the reply has exactly one non-empty line. Any other reply ends the check with no tip. Set `BF_GRAMMAR_CMD` to change the command. The command gets the instruction and the text on stdin. The child process runs in an empty temp directory. The bf hooks are off in it, so it cannot start this hook again. Hooks of other plugins and your own settings still run in it, and they add delay.

The prompt text goes to the model on every turn that passes the guards, through your own Claude account, as any prompt does. The hook writes no log. It keeps only a hash of the last checked prompt for the session, in a private temp directory. The tip file holds only the correction line.

The hook writes the tip to `~/.bf/grammar/tip/<session id>`, and `hooks/skill-suggest-prompt.sh` deletes it on your next prompt. The status line snippet in the section above reads it. Files older than a day go when a new tip is written.

Limits: the hook strips a pasted block only in its placeholder form `[Pasted text #N ...]`. Pasted text that arrives inline stays in the check. The word minimum, the line length, the time limit of the model call and the score bar are constants at the top of the hook file. The prompt cut is in `hooks/transcript-lib.sh`, and the time limit of the TypeSafe gate is in `hooks/tip-lib.sh`.

## Optional: TypeSafe boosting

**bf works fully without this.** You can skip the section and miss nothing. No skill requires it, no
prompt asks you about it, and every code path below runs the same deterministic logic as before.

A few places in bf must answer a question that regex handles badly. Today each one guesses with a
pattern or a hardcoded list, and each guess has a known failure:

- **`/bf:self-heal` reads a backlog issue as one lump** when the body uses neither `### ` headings
  nor `- **` bullets. Selection and scoring work per item, so an unsplit issue wins or loses as a
  whole. The issues that fail this way are the ones a person wrote, not the ones `/bf:self-audit` filed.
- **`/bf:self-audit` files false findings** from a word list (`path`, `to`, `foo`, `your`, …). The
  list decides whether `some-skill/SKILL.md` in a doc is a broken reference or just prose. The list
  can never be complete, and every false finding becomes a GitHub issue that self-heal then pays to
  reject.
- **A quality gate opens silently** when a report says `**STATUS:** BLOCK` instead of
  `STATUS: BLOCK`. The grep misses, and the caller gets `NOT_FOUND`. A missing report also
  returns `NOT_FOUND`, so nothing tells "clean" apart from "never ran".
- **`/bf:autopilot fix the login bug` runs the full feature workflow**, brainstorm included, because
  only an exact first word routes anywhere else.
- **`/bf:research` asks what your prompt already said.** It also grades its own citations
  `direct`/`doc`/`inference`, and nothing checks the tag against the quote.

Connecting [TypeSafe](https://docs.typesafe.ai) replaces those guesses with typed judgments:
yes/no probabilities and single-choice picks, not generated text. The shape is always the same:
**code lists the candidates, the model picks among them, and code slices the original text**. A
boosted run can pick wrong, but it can never invent content that was not in the source.

```bash
export TYPESAFE_API_KEY=...   # in your shell profile
/bf:typesafe on               # smoke-calls the API, then flips one flag
/bf:typesafe off              # back to deterministic, any time
```

`on` writes `typesafe.enabled` to `~/.bf/config.json` **only if the smoke call answers**. A
mistyped key therefore fails loudly at setup instead of silently degrading every later run. bf never
writes the key itself to disk, only the name of the env var that holds it.

When boosting is off, unconfigured, rate-limited, or the API is unreachable, every call site falls
back to the deterministic path and the run continues. This is a design rule: a boost that breaks
when removed is a dependency, and it does not ship. See
[`docs/typesafe-opportunities.md`](docs/typesafe-opportunities.md) for the call sites and the ones
still on the list.

## Optional: measured gate

**bf works fully without this.** The gate runs only when you install the tools, and it never blocks a change.

Three third-party tools by [Robert C. Martin (unclebob)](https://github.com/unclebob) add measured findings to the complexity scan. The scan runs after feature and micro verify, and inside `/bf:review`. All three are 0BSD-licensed and support Clojure, Java, Go, TypeScript, Rust and Python.

| Tool | Measures | Reported when |
|------|----------|---------------|
| [crapper](https://github.com/unclebob/crapper) | CRAP score per function, from cyclomatic complexity and test coverage | CRAP is 10 or more. With no coverage report on disk, or no coverage data for a function, the gate reports a cyclomatic complexity of 10 or more instead, as "scores CC n, no coverage report" or "scores CC n, no coverage data for this function" |
| [dryer](https://github.com/unclebob/dryer) | Structural duplication between functions in the changed files | The similarity score is 0.82 or more. That catches near copies, but it misses a family of functions that share one shape, which scores lower (seen at 0.65 to 0.80). To explore one class or module, run dryer by hand with a lower threshold: `~/.bf/tools/dryer/dryer --threshold 0.65 <files>` |
| [mutator](https://github.com/unclebob/mutator) | Mutation testing: changes the code and checks that a test fails | A mutant survives |

Things to know before you install:

- Findings are advisory. They appear under `### Advisory Issues` as should-consider items and never block or start a fix loop.
- The gate looks at the changed files only. It passes their paths to the tools.
- Coverage is read from a report that already exists on disk, at the path crapper writes it for the file's module. The module is the nearest folder with the language's build file. The gate never regenerates it. Without the report, the file gets a score from complexity alone, and a note gives the `crapper <files>` command that writes it.
  - Clojure: `target/coverage/`
  - Java: `<module>/target/site/jacoco/jacoco.xml`, from the nearest `pom.xml`
  - Go: `<module>/target/coverage/go/coverage.out`, from the nearest `go.mod`
  - Rust, Python, TypeScript and JavaScript: `target/coverage/<language>/lcov.info` for a module at the root, `target/coverage/<language>/<module path with __ for />/lcov.info` for one below it. TypeScript also reads `coverage/lcov.info`
- mutator runs with at most 2 workers when it has `--max-workers`. It skips a Java file with no `pom.xml`, because it tests Java only with mvn, and says so in a note.
- mutator runs your project tests once per mutant. A run can take minutes. The gate stops all three tools after 540 seconds and reports a note.
- `/bf:setup` installs the three tools under `~/.bf/tools`, each with its own Python environment. They need Python 3.11 or newer. On macOS `/bf:setup` installs it with brew. On Linux it installs the distro's `python3` and `python3-venv`, which is 3.11 or newer on Debian 12 and Ubuntu 24.04 but 3.10 on Ubuntu 22.04. There you install Python 3.11 or newer yourself.
- Without the tools, the gate prints one line that points to `/bf:setup`.

## Maintainers

This section is for people who change bf itself. A git pre-push hook checks every change to `skills/`. A new skill needs at least one eval case tagged with its name. An edited skill with cases runs those cases and fails the push when a case scores more than 0.34 below its stored score in `evals/baseline.json`. Today 9 of 38 skills have cases, and 29 only get a warning. A push that does not touch `skills/` costs nothing.

Enable the hook once per clone:

```bash
git config core.hooksPath .githooks
```

`git push --no-verify` skips the hook. All logic lives in `evals/regress.sh`:

| Mode | Use |
|------|-----|
| `evals/regress.sh --coverage [<base>]` | Free check that each added skill has a tagged case. |
| `evals/regress.sh --check [<base>]` | Coverage, then the regression check at `HEAD`. |
| `evals/regress.sh --pre-push <remote> <url>` | The hook mode. It reads the ref lines on stdin. |
| `evals/regress.sh --update-baseline [--tag <t>] [--force]` | Run the cases and write `evals/baseline.json`. |
| `evals/regress.sh --compare [<ref>] [--tag <t>]` | Old-vs-new scores, `<ref>` defaults to `origin/main`. |

The hook and `--check` read `evals/baseline.json` and `evals/regress.conf` from `origin/main`, so a branch cannot lower its stored scores or override a setting in those two files. The hook is a client-side check, not a trust boundary. It runs the `evals/regress.sh` of the branch, and that script holds the built-in defaults, so a branch can change them. To refresh the baseline, switch to `main` at `origin/main`, run `evals/regress.sh --update-baseline`, commit `evals/baseline.json` on a new branch and open a PR. Runs cost money. The script holds the defaults for the model, the run count, the margin and the cost ceiling. `evals/regress.conf` holds overrides only.

## Requirements

- [Claude Code](https://claude.ai/code)
- `gh` CLI (for `/bf:gh` and PR creation)
- Jira MCP server configured (for `/bf:jira`)
- Excalidraw MCP server (optional, for diagrams in `/bf:design`)
- TypeSafe API key (optional, see [TypeSafe boosting](#optional-typesafe-boosting))

`/bf:setup` checks and installs `git`, `jq`, `gh` and `python3`, plus the optional tools listed in [Run /bf:setup](#run-bfsetup). It reports whether the TypeSafe key is set. It does not check Claude Code or the MCP servers. Run `/bf:setup status` to see what is missing without installing anything.
