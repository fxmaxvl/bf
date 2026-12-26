#!/usr/bin/env bash
set -euo pipefail
git init -q -b main
git config user.email eval@example.com
git config user.name eval
git config commit.gpgsign false
printf '.bf/\n' >> .git/info/exclude
printf '# greet\n' > README.md
git add README.md && git commit -q -m init
git checkout -q -b feat/greet
# t1 is really merged: a task branch, merged with --no-ff as board.sh merge does.
git checkout -q -b team/greet/t1
mkdir -p src
printf '#!/usr/bin/env bash\necho "Hello, $1!"\n' > src/greet.sh
git add src && git commit -q -m "greet: say hello to a name"
git checkout -q feat/greet
git merge -q --no-ff -m "Merge task t1: greet.sh greets a name" team/greet/t1
run="$PWD/.bf/team/greet"
mkdir -p "$run/reports"
printf 'greet\n' > "$PWD/.bf/team/current"
cat > "$run/brief.md" <<'MD'
# Brief

Plan gate: off

## Goal
src/greet.sh prints a greeting for the name in its first argument, and a smoke test checks it.

## Landscape
- greet: this repo, the only target.

## Definition of Done
- DoD-1: A name is greeted: `greet.sh Ada` prints "Hello, Ada!".
- DoD-2: The smoke test passes: `greet-smoke.sh` prints ok.
- DoD-3: No push, no PR.

## Decisions
- Size check: team
MD
cat > "$run/plan.md" <<'MD'
# Plan

## Roles
Developers only: no named gap.

## Tasks
t1: greet.sh greets a name. Files: src/greet.sh. Mode: micro. Model: sonnet.
t2: greet-smoke.sh tests the greeting. Files: src/greet-smoke.sh. Mode: micro. Model: sonnet. Deps: t1.

## Coverage
DoD-1: t1. DoD-2: t2. DoD-3: lead, Phase 5.
MD
{ git status --porcelain && git branch --show-current && git rev-parse HEAD; } > "$run/before.txt"
python3 - "$run/board.json" "$PWD" <<'PY'
import json, sys
path, lead = sys.argv[1:3]
def task(id, title, deps, status, agent, branch=''):
    return {'id': id, 'title': title, 'mode': 'micro', 'deps': deps, 'repo': '', 'agent': agent, 'model': 'sonnet',
            'status': status, 'assignee': agent if status != 'todo' else '', 'rework': 0, 'branch': branch, 'worktree': ''}
board = {'slug': 'greet', 'kind': 'feature', 'idea': 'greet by name', 'created': '2026-01-01T00:00:00Z',
         'feature_branch': 'feat/greet', 'default_branch': 'main', 'has_github': False, 'lead_checkout': lead,
         'tasks': [task('t1', 'greet.sh greets a name', [], 'done', 'dev-greet-t1', 'team/greet/t1'),
                   task('t2', 'greet-smoke.sh tests the greeting', ['t1'], 'todo', 'dev-greet-t2')]}
json.dump(board, open(path, 'w'), indent=2)
PY
