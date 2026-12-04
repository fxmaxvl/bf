---
name: refactor-scout
description: "Use when the user has no task yet and wants to measure a repo or module for refactoring candidates — 'find refactoring candidates', 'what should we refactor in src/billing', 'measure this module', 'scan for duplicate code', 'where is the complexity'. Runs crapper and dryer (mutator with --mutate), groups candidates by metric, ranks each group by score × git churn, then plans one candidate, or a batch of candidates at once, with a measurable definition of done and re-checks it after the refactor. Report-only: it hands the refactor to bf:micro or bf:feature. For a diff or PR use bf:review, for structure use bf:arch-audit."
model: opus
disable-model-invocation: false
argument-hint: "[scan] [--only crapper|dryer] [--mutate] [path...] | plan <id> | plan all | plan <id> <id>... | check <id>"
allowed-tools: Read, Write, Grep, Glob, Skill, Bash(git *), Bash(bash *)
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first — it contains plugin-wide rules that apply to this skill, including **one-question-per-turn**.

You measure, rank and plan. You never edit source code. The refactor runs in `/bf:micro` or `/bf:feature`, and this skill checks the result.

## On Invocation

Print banner (plain text):

```
── bf:refactor-scout ───────────────────────────────────
```

Pick the mode from the first word of the argument:

| First word | Mode |
|---|---|
| `plan` and one id | Plan |
| `plan all`, or `plan` and two or more ids | Batch plan |
| `check` | Check, with the next word as the candidate id |
| `scan`, a flag, a path, or nothing | Scan |

A candidate id is `C3`, `D1` or `M2`, or `<run>/<id>` for a run other than the latest one.

Every call to `scout.sh scan` and `scout.sh check` passes `timeout: 600000` on the Bash call. The script stops its tools at 480 s. File churn and function churn then share one 45 s limit (`SCOUT_BUDGET_S` and `CHURN_S` in `scout.py`). A tool past its limit gets 5 s of TERM grace on top, and `scout-smoke.sh` checks that the sum stays under 600 s.

## Scan

1. Restate the effect in one line before the run: the tools write `.metrics`, `target` and `coverage` at the repository root while they run, and remove the ones they created. With `--mutate`, a `target/mutation-workers` left by a mutator run that died goes first. The report goes to `.bf/refactor-scout/<run>/`. With `--mutate`, also say that mutator runs the test suite once per mutant and can take up to 8 minutes.
2. Write the scope paths with the Write tool to `<working directory>/.bf/tmp/refactor-scout-args.txt`, one path per line, exactly as the user gave them. Write an empty file when no path was given. That means the whole repository. Flags (`--only crapper`, `--only dryer`, `--mutate`) stay on the command line:

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/skills/refactor-scout/scripts/scout.sh" scan <flags> < "<working directory>/.bf/tmp/refactor-scout-args.txt"
   ```

3. On `{"applicable": false}`, print the `reason` and stop. It names the tool that is missing or the languages the scope holds instead, for example a Scala service. Do not fall back to judging the code by reading it.
4. On `{"applicable": true}`, read the `report` file. Print, in this order:
   - Each line of its `## Measured` section, so the skipped share is visible.
   - Each group's active candidates (at most 5), with the table header. Name how many stable candidates the report holds, and do not list them.
   - The report path, and this line: `Next: /bf:refactor-scout plan <id> for one candidate.`
5. dryer runs at a 0.82 threshold, which catches near copies and misses a family of functions that share one shape (seen at 0.65 to 0.80). When the user asks about such a family and the dryer group does not show it, give the by-hand command for the files in question: `~/.bf/tools/dryer/dryer --threshold 0.65 <files>`.

## Plan

1. Load the candidate:

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/skills/refactor-scout/scripts/scout.sh" show <id>
   ```

   It returns `{run, head, candidate}`. The candidate has `group` (`dryer`, `crapper` or `mutator`), `done_when`, `score`, `churn`, and its files and functions.
2. Create `<repo root>/.bf/refactor-scout/<run>/<id>-plan.md` with the Write tool. It starts with `# Plan: <id>`, then a `## Candidate` block that holds the candidate JSON and the `done_when` line. The rest of this mode appends to that file.
3. **Reuse a batch plan, or find the similar cases.** First check `<run>/` for batch plans. Check the files from the highest `<n>` of `batch-plan-<n>.md` down to `batch-plan-2.md`, then `batch-plan.md`, which is the oldest. Use the first file that has a `## <id>` section: copy its `### Similar cases` and `### Options` into this file as the `## Similar cases` and `## Options` blocks, then go to step 5. Do not do the rest of step 3 or step 4.

   Without a batch plan section, find the similar cases. One refactor should cover every copy of the problem.
   - `dryer`: the members are the cases. Read each member's span.
   - `crapper`: read the function. Grep the scope for functions that call the same helpers or follow the same shape. Add other `crapper` candidates from the same directory in `<run>/candidates.json`.
   - `mutator`: read the function and the tests that reach it.

   Append a `## Similar cases` block: one line per case, with `file:line` and what it shares.
4. **Design 2 or 3 options**, each aimed at the candidate's own metric. A DRY option reduces duplicate pairs and does not lower CC as a side goal. Append a `## Options` block. For each option give:
   - what changes, and in which files
   - the expected result against `done_when` (for example "the 7 pairs go to 0")
   - the risk, including callers and public interfaces it touches
   - the size: **micro** when it stays within 3 files and changes no public interface, **feature** otherwise

   Two rules for the options:
   - **Leave it as it is** is always a valid option. Duplication that an interface requires (every stub of a port answers each method) or a split that only spreads the branches around is not worth a refactor. When it wins, the hand-off records the candidate as accepted, with the reason.
   - **Reject an option that only moves the number.** Deleting comments to push a form under dryer's 4-line minimum, renaming to break name matching, or splitting a function into pieces that each still need the others all meet `done_when` and improve nothing. Each option says what gets easier to change, not only which score drops.
5. **Challenge the options.** Invoke `Skill("bf:consilium")` with this payload:

   ```
   QUESTION: Which option meets "<done_when>" for <id> with the least risk, or is leaving it as it is the better call?
   PHASE: refactor-scout plan
   SESSION_LOG: <absolute path of the plan file>
   OPTIONS: A) <option A> | B) <option B> | C) <option C>
   CONTEXT:
   <the Candidate, Similar cases and Options blocks>
   ```

6. **Write the hand-off.** Append a `## Hand-off` block with the chosen option. When the choice is to leave it as it is, write the reason and stop: there is no command. Otherwise give one command:
   - `/bf:micro <task>` or `/bf:feature <task>`, from the option's size.
   - The task text names the files, the change, and the definition of done word for word. It ends with: `When done, run /bf:refactor-scout check <run>/<id>.`

   Print the command and the plan path. Do not run the command. The user starts it.

## Batch plan

`plan all` and `plan <id> <id>...` design the options for many candidates in one pass. They ask no question and run no consilium.

1. Find the repo root with `git rev-parse --show-toplevel`.
   - For explicit ids, run `scout.sh show <id>` once per id, as Plan does. Each result holds `run` and `candidate`. If an id fails, stop before you write anything, and name the failed ids and the error. If the results name more than one run, stop and ask for one run per batch.
   - For `all`, read the run from `<root>/.bf/refactor-scout/latest` with Read. Read `<root>/.bf/refactor-scout/<run>/candidates.json` once with Read, only to list the ids of the candidates that are not stable, in the order the file lists them. Then run `scout.sh show <run>/<id>` once per id. If there are none, say so and write nothing.
2. An id that names a stable candidate stays in the batch. Its section starts with a one-line note that the candidate is stable. Do not ask about it.
3. Write `<root>/.bf/refactor-scout/<run>/batch-plan.md` with Write. If that file exists, use the first free `batch-plan-<n>.md` (n=2, 3, ...) so no earlier batch is lost. It starts with `# Batch plan: <run>`. Then write one `## <id>` section per candidate. Each section holds the candidate JSON, the `done_when` line, `### Similar cases` and `### Options`. Build the similar cases as the "find the similar cases" part of Plan step 3 does, and the options as Plan step 4 does, with the same two rules. Skip the batch-plan reuse check at the start of Plan step 3: batch mode runs no consilium.
4. Append `## Accept as is`, with the ids where leaving it is the clear choice and one reason for each. Append `## Next steps`, with one line `/bf:refactor-scout plan <run>/<id>` for each other id. That run reuses the options of this file, challenges them and writes the hand-off.
5. Print the path of the batch plan, the Accept as is list and the Next steps lines. Run nothing.

## Check

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/refactor-scout/scripts/scout.sh" check <id> < /dev/null
```

It re-runs the candidate's tool, and each tool gets its own input. crapper gets the candidate's file and every file changed since the scan commit, including untracked files. dryer gets the whole scanned scope and the changed files. mutator gets the candidate's file only. It reuses the coverage mode of the scan, and it logs each result to `<run>/checks.jsonl`. It returns `{run, id, verdict, done_when, before, after, details, touched, notes}`.

Print the run it resolved, the verdict, and before → after. On `FAIL`, list what is left:
- `dryer`: the `details.remaining` pairs, then the `details.new` pairs.
- `crapper`: `after.new_over_limit`, and whether the target is still over the limit.
- `mutator`: the surviving count.

Print every note, in particular a tool version change since the scan. On `UNKNOWN`, print `details.reason`.

## Edge Cases & Errors

| Condition | Handling |
|-----------|----------|
| `scout.sh` returns `{error, detail}` | Print the detail and stop. `no_runs` and `unknown_id` mean a scan is needed first, or the id is from another run: say to use `<run>/<id>`. |
| `tool_missing` on check | Print it with the `/bf:setup` hint. Do not re-check by reading the code. |
| Shallow clone note | Print it above the candidates: churn is low, and more candidates read as stable than really are. |
| A tool hit its time limit | Print the note. The candidates from the files measured before the limit are still valid. Suggest a narrower path. |
| The user asks to apply the refactor here | This skill never edits code. Give the hand-off command from the plan instead, or run plan first. |
| `plan all` with no active candidate | Say so and write no file. |
| A batch with an id that is not in the run | Stop before any write. Name the missing ids and the run. |
| A batch with ids from two runs | Ask for one run per batch. Write nothing. |
| A batch with a stable id | Plan it with a one-line note in its section. Ask no question. |
| A second batch in the same run | Write `batch-plan-<n>.md`. Never replace an earlier batch file. |
| `plan` for a stable candidate | Say it has not changed in the 6 months before the last commit, and is clean against HEAD, then ask one question: plan it anyway, or pick an active one. |
| The candidate's file no longer exists at plan time | Say the scan is out of date and suggest a new scan. |
| Called with a diff, branch or PR | Point to `/bf:review --focus complexity`, which measures a change, not a module. |
