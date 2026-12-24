# Prepare: the landscape

Before Phase 1, the lead finds out what the work lives in and which rules govern it. Developers see
none of this directly. The lead passes each one only the lines its task needs.

## 1. Name the repos

List every repo the input names or implies. That means the session repo and the repos a spec or an
issue mentions. It also means any knowledge ("brain") repo that the user or a rule file points to. Give each one a role:

- **target**: code changes land here. Each target outside the session repo needs a local checkout.
  When one is missing, say in one line that `gh repo clone <owner/repo> <path>` will clone it, then
  clone it.
- **brain**: knowledge and approaches, such as architecture notes, ADRs, glossaries, playbooks, a
  spec-driven method and its specs. Read-only for the run, unless its framework keeps the change
  artifacts there (see 3).
- **reference**: code to read for patterns or contracts, never changed.

When the role of a repo is unclear, ask one question.

## 2. Survey them

Write the paths, one per line, with the Write tool to `<working directory>/.bf/tmp/team-repos.txt`, then run
`bash "${CLAUDE_PLUGIN_ROOT}/skills/team/scripts/landscape.sh" < "<working directory>/.bf/tmp/team-repos.txt"`.
Per repo it returns the git facts, the rule files (`AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`),
the ADR folder, the `.bf/conventions` files, and any spec framework it finds. Read every rule file
and the brain repo's entry docs. Skim the rest, and go deeper only where the task needs it.

## 3. Follow the framework

A spec or workflow framework that a repo or the brain uses wins over the run's own formats where
they overlap. The lead writes its documents (specs, proposals, task lists), because they are plans,
not code. Developers never edit them, so parallel developers cannot collide there.

- **OpenSpec** (`openspec/`): in Phase 3, draft the change under `openspec/changes/<change-id>/`:
  `proposal.md`, `tasks.md` and the spec deltas, as the repo's `openspec/AGENTS.md` or
  `openspec/project.md` describes. When the CLI exists, run `openspec validate <change-id>`. When the
  plan-gate line in `brief` is on, the Phase 3 plan question approves the proposal. Otherwise the proposal is part of the lead's plan. When
  the repo's own spec rules require the user to approve a proposal, ask the user. Each `tasks.md`
  item maps to a board task. Tick an item when you accept its task. Add `openspec archive
  <change-id>` to the DoD unless the repo's rules say the archive happens after merge.
- **Spec Kit** (`.specify/`): the feature's `spec.md`, `plan.md` and `tasks.md` under `specs/<n>-<name>/`
  play the same parts. Follow the repo's `.specify/` templates and constitution.
- **ADRs:** a decision that contradicts or extends an ADR gets a new ADR through `/bf:adr-writer`
  before Phase 5, in the repo that holds it.
- **Other methods:** the brain or a rule file may prescribe a design-doc template, an RFC step or a
  review checklist. Find its rules and follow them. Say in one line which ones apply.

When the framework's artifacts live in the brain repo, the brain is also a target for those
documents. Commit them there on its own `feat/<slug>` branch, and give it its own PR line in the DoD.

## 4. Record it

Write `## Landscape` in `brief`:

```
- <repo> · <role> · <checkout path> · <default branch>
  rules: <files that apply, one line on what they require>
  framework: <name, and the artifacts this run will produce, or "none">
```

Then add `## Approaches` with the brain's guidance that shapes this work, each line with its
source path. Planning and briefs draw from these two sections.

## Other target repos during the run

- **Interfaces:** agree the interfaces between the repos and write them under `## Decisions` in
  `brief` before you pick roles for each deliverable.
- **Setup:** run `board.sh repo <name> --path <checkout>` for each target other than the session
  repo. It adds the lead's worktree for that repo, on `feat/<slug>`, inside the run folder. When the
  repo has no `origin/HEAD`, main or master, it fails with `no_default_branch`. Set `origin/HEAD`
  (`git remote set-head origin -a`) or create a local main or master branch, then run it again.
- **Tasks:** one task touches one repo. Add `--repo <name>` for a task outside the session repo. There
  a task is `micro`, `research`, `product` or `qa`. Only `micro` changes code, because only
  `/bf:micro` can work in another repo's checkout.
  Split bigger work there into micro-sized tasks. A change that spans repos becomes one task per
  repo, ordered with `--deps` (the producer before the consumer, the contract before its users).
- **Dispatch:** `board.sh ready` hands out one other-repo `micro` task at a time, and lists the rest
  under `held`. Role tasks keep no micro state and are never held. The developer runs from the session repo, so micro keeps its state in the session
  repo's single `.bf/sessions/build-state.json`, and a second run would overwrite it. No
  `board.sh branch` and no `isolation`. In the brief, name the target repo and its
  checkout path as micro's target, and add the other-repo lines from `dev-brief.md`.
- **Review:** the report gives the checkout and branch. Record them with
  `board.sh set <id> branch=<branch> worktree=<checkout>`, and review the diff with
  `git -C <checkout> diff <repo feature branch>...HEAD`. `board.sh merge <id>` merges into that
  repo's lead worktree. Once it is merged, archive the task's micro state, so the next other-repo task
  and any later bf run start clean:
  `bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh" --archive`.
- **Rework, conflict rework and re-spawn:** the task keeps its checkout and branch from the first
  round. Name the recorded `worktree` and `branch` in the message or the brief, and tell the developer
  to continue in them. Micro must not start a second checkout, because that one starts from the
  remote's default branch and loses the first round. `board.sh recover <id>` changes nothing for an
  other-repo task. It returns the recorded `checkout` and `branch`, which are empty in the first round.
  Before a re-spawn, read the `## Target Repos` block of the old developer's session log in the session
  repo, and record it with `board.sh set <id> branch=<branch> worktree=<checkout>`. When there is no such
  block, the new developer starts fresh. Check
  `git -C <checkout> status` before a re-spawn: uncommitted work there is the old developer's.
- **Phase 5:** run the checks in each repo's lead worktree. Commit the files the lead owns there
  by explicit path first (`git add -- <paths>`, then `git commit -m <msg> -- <paths>`). Open one PR
  per target repo with this command, and make each PR body link the others:
  `bash -c 'cd "<lead worktree>" && bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/finalize-git.sh" --push-only --pr-title <title> --pr-body-file <file>'`.
  `--push-only` stages nothing and commits nothing, so no uncommitted file of the user goes along.
  A DoD item that holds for one repo must hold for each.
