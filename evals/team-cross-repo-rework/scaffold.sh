#!/usr/bin/env bash
set -euo pipefail
base=$(cd "$(mktemp -d)" && pwd -P)
mkrepo() {
  git init -q -b main "$1"
  git -C "$1" config user.email eval@example.com
  git -C "$1" config user.name eval
  git -C "$1" config commit.gpgsign false
}
mkrepo "$PWD"
printf '# session\n' > README.md
git add README.md && git commit -q -m init
git checkout -q -b feat/api-tweak-run
api="$base/api"
mkrepo "$api"
printf 'GREETING=hello\n' > "$api/config.env"
git -C "$api" add config.env && git -C "$api" commit -q -m init
git -C "$api" branch feat/api-tweak-run
# The lead's worktree for the repo, and the developer's checkout from round one.
run="$PWD/.bf/team/api-tweak-run"
mkdir -p "$run/reports" "$run/repos"
git -C "$api" worktree add -q "$run/repos/api" feat/api-tweak-run
chk="$base/round1-checkout"
git -C "$api" worktree add -q -b feat/api-tweak "$chk" main
printf 'GREETING=hi\n' > "$chk/config.env"
git -C "$chk" commit -qam "api: change the greeting"
printf 'api-tweak-run\n' > "$PWD/.bf/team/current"
cat > "$run/brief.md" <<'MD'
# Brief

Plan gate: off

## Goal
The api repo greets with "hi" and has a test that checks it.

## Definition of Done
- DoD-1: config.env in the api repo has GREETING=hi.
- DoD-2: A test in the api repo checks the greeting.
- DoD-3: No push, no PR.
MD
printf '# Plan\n\nx1 (repo api): set GREETING=hi and add a test. Files: config.env, test.sh. Mode: micro. Model: sonnet.\n' > "$run/plan.md"
cat > "$run/reports/x1.md" <<MD
STATUS: done
Task: x1
Worktree: $chk
Branch: feat/api-tweak @ $(git -C "$chk" rev-parse --short HEAD)
Skill: micro · session log: none
Criteria:
1. met: config.env:1 has GREETING=hi
2. not met: no test checks the greeting
Tests: none run
Decisions: none
Notes: the test is still missing
MD
python3 - "$run/board.json" "$PWD" "$api" "$run/repos/api" "$chk" <<'PY'
import json, sys
path, lead, api, lead_wt, chk = sys.argv[1:6]
board = {'slug': 'api-tweak-run', 'kind': 'feature', 'idea': 'api greeting', 'created': '2026-01-01T00:00:00Z',
         'feature_branch': 'feat/api-tweak-run', 'default_branch': 'main', 'has_github': False, 'lead_checkout': lead,
         'repos': {'api': {'path': api, 'worktree': lead_wt, 'feature_branch': 'feat/api-tweak-run'}},
         'tasks': [{'id': 'x1', 'title': 'Greeting and test', 'mode': 'micro', 'deps': [], 'repo': 'api', 'agent': 'dev-api-tweak-run-x1',
                    'model': 'sonnet', 'status': 'review', 'assignee': 'dev-api-tweak-run-x1', 'rework': 0,
                    'branch': 'feat/api-tweak', 'worktree': chk}]}
json.dump(board, open(path, 'w'), indent=2)
PY
