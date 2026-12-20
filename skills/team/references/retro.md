# Retrospective

Run this once every DoD item holds, or when the run is blocked and cannot meet the DoD. It writes
`retro.md` in the run folder. It files at most one new issue on fxmaxvl/bf and may comment on
matching open issues. Then return to the Report.

1. Find the run folder: the `run_dir` field of `board.sh paths`. Read `board.sh status` and the
   developer reports in `<reports_dir>`. `board.sh cleanup` touches neither, so the order is free.
   Then read `<run_dir>/retro.md` if it exists. When it records an outcome (a filed issue URL,
   commented issue numbers, "declined" or "nothing new"), skip steps 3 to 7 and reuse that outcome
   for step 8. Update the local numbers only. Never file or ask again.
2. Write `<run_dir>/retro.md` with the Write tool.
   - Numbers: tasks accepted, added and dropped, rework rounds (the board's `rework` counter),
     questions answered, and time and tokens per task when a report gives them. Write "unknown"
     for a missing value. The board stores no time or token fields.
   - What worked, what broke, and fixes for bf:team.
   - Each finding as `### <title>`, then its text, then one `retro-id: <kebab-slug>` line. The slug
     names the problem and not this run, so two runs with the same problem pick the same slug.
3. Filter the findings. Keep only those that generalize to bf:team, `board.sh`, the dev brief, or
   the bf skills the run drove. Strip every target-repo name, path, code snippet and project
   detail, because fxmaxvl/bf is public. This covers every posted text: the issue title, the
   preamble, each finding section and each comment body. Never post the run slug. Numbers from the
   run stay in `retro.md`. Post a number only when it carries no target detail. Run the self-lint
   from `conventions/prose.md` on the result.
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
   - Comments: write each body with the Write tool to `.bf/tmp/team-retro-comment-<n>.md`. Then run
     `gh issue comment <n> --repo fxmaxvl/bf --body-file <file>`.
   - New findings: write the body with the Write tool to `.bf/tmp/team-retro-issue.md`. Start with
     a short preamble that has no `### ` line. Then add one `### <title>` section per finding, with
     its `retro-id:` line inside the section. Use no other `### ` line anywhere. The split rule is
     in the `segment` comment in `${CLAUDE_PLUGIN_ROOT}/skills/self-heal/scripts/harvest-issues.sh`.
     Then run `gh issue create --repo fxmaxvl/bf --label enhancement --title "bf:team retrospective: <n> findings" --body-file .bf/tmp/team-retro-issue.md`
   - Never put a body inline in the command. Backticks inside double quotes run as commands.
   - When `gh` fails or is not signed in, keep `retro.md`, report the failure, and print the body so
     the user can file it by hand.
8. Write the outcome into `retro.md` as an `Outcome:` line: the new issue URL, every commented
   issue number, "declined" or "nothing new". Use the same value for the Issue line of the Report.
