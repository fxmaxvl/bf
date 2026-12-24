# Retrospective

Run this once every DoD item holds, or when the run is blocked and cannot meet the DoD. It writes
`retro.md` in the run folder. It files at most one new issue on fxmaxvl/bf and may comment on
matching open issues. Then return to the Report.

1. Find the run folder: the `run_dir` field of `board.sh paths`. Read `board.sh status` and the
   reports in `<reports_dir>`. `board.sh cleanup` runs after the retro.
   Then read `<run_dir>/retro.md` if it exists. Its `Posted:` and `Outcome:` lines record an
   earlier pass (steps 7 and 8). A new issue URL or "declined" is final. Then skip steps 3 to 7,
   reuse that outcome for step 8, and update the local numbers only. Any other outcome
   ("nothing new", "gh failed") runs steps 3 to 7 again. Treat every issue in `Posted:` as already done: never
   comment on it again, and plan no new issue when `Posted:` holds one.
2. Write `<run_dir>/retro.md` with the Write tool. Keep any `Posted:` line from an earlier pass.
   - Numbers: tasks accepted, added and dropped, rework rounds (the board's `rework` counter),
     questions answered, and tokens per task when a report gives them, never per role. Write
     "unknown" for a missing value.
   - Roles: run `bash "${CLAUDE_PLUGIN_ROOT}/skills/team/scripts/role-numbers.sh" <run_dir>`. Write one
     table row per entry of `roles`: tasks, dropped, rework rounds, task time and review wait.
     Task times are sums of parallel work, so a sum can be larger than the run time. Put the
     `missing` tasks of a time and `includes_pause` beside its number. On an `error`, write
     "unknown".
   - The review wait of QA also holds the time to turn its report into tasks, and any wait for the
     user there. Say so beside the QA row. Count the bugs found after acceptance from the
     `Bug after acceptance:` lines in `brief`. When no QA check ran, write "not measured", not 0.
   - What worked, what broke, and fixes for bf:team.
   - Each finding as `### <title>`, then its text, then one `retro-id: <kebab-slug>` line. The slug
     names the problem and not this run, so two runs with the same problem pick the same slug.
3. Filter the findings. Keep only those that generalize to bf:team, `board.sh`, the briefs, or
   the bf skills the run drove. Strip every target-repo name, path, code snippet and project
   detail, because fxmaxvl/bf is public. This covers every posted text: the issue title, the
   preamble, each finding section and each comment body. Never post the run slug. Numbers from the
   run stay in `retro.md`. Post a number only when it carries no target detail. Run the self-lint
   from `${CLAUDE_PLUGIN_ROOT}/conventions/prose.md` on the result.
4. Dedupe each kept finding with two searches.
   - By id: `gh issue list --repo fxmaxvl/bf --state all --search '"retro-id: <slug>" in:body' --limit 50 --json number,state,url,body --jq '[.[]|select(.body|contains("retro-id: <slug>"))|{number,state,url}]'`
     The `contains` filter is needed. GitHub phrase search splits on hyphens, so slugs that share
     words can match the wrong issue.
   - By words: `gh issue list --repo fxmaxvl/bf --state open --search '<3 to 5 keywords from the title>' --limit 5 --json number,title,url --jq '[.[]|{number,title,url}]'`
     This finds issues that bf:session-summary or bf:self-audit filed with no `retro-id`. Judge from
     the title. Read a body only when the title is unclear.
   - Open match: plan a comment on that issue. The open issue wins over a closed one. This holds
     when one id matches both, and when the id search hits a closed issue while the word search
     hits an open one. Comment on the open issue.
   - Closed match by id and no open match: skip it, because it is fixed or settled. Note it in
     `retro.md`.
   - No match: the finding is new.
5. When no new finding and no planned comment remains, say so in one line and file nothing.
6. Otherwise ask one question. List the new findings and the planned comments. Ask: file them on
   fxmaxvl/bf, or keep the retro local. Issues and comments are public posts, so nothing posts
   before the answer. On decline, do not ask again.
7. On yes:
   - Comments: write each body with the Write tool to `<working directory>/.bf/tmp/team-retro-comment-<n>.md`. Then run
     `gh issue comment <n> --repo fxmaxvl/bf --body-file <file>`. After each post that succeeds,
     add `#<n>` to the `Posted:` line of `retro.md` at once, so a later pass never posts it twice.
   - New findings: write the body with the Write tool to `<working directory>/.bf/tmp/team-retro-issue.md`. Start with
     a short preamble that has no `### ` line. Then add one `### <title>` section per finding, with
     its `retro-id:` line inside the section. Use no other `### ` line anywhere. The split rule is
     in the `segment` comment in `${CLAUDE_PLUGIN_ROOT}/skills/self-heal/scripts/harvest-issues.sh`.
     Then run `gh issue create --repo fxmaxvl/bf --label enhancement --title "bf:team retrospective: <n> findings" --body-file <working directory>/.bf/tmp/team-retro-issue.md`
     On success, add its URL to the `Posted:` line at once.
   - Never put a body inline in the command. Backticks inside double quotes run as commands.
   - When `gh` fails or is not signed in, stop posting. Keep `retro.md`, report the failure, and
     print the bodies not yet posted so the user can file them by hand.
8. Write the outcome into `retro.md` as one `Outcome:` line. Build it from the `Posted:` line,
   which holds the posts of every pass:
   - the new issue URL, plus the commented numbers when there are any
   - the commented numbers, when only comments were posted
   - `declined`, `nothing new` or `gh failed`, only when `Posted:` is empty
   The Report's Issue line shows the URL or the numbers. For the last three values it shows
   `none (<value>)`, for example `none (declined)`.
