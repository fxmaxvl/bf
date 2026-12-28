#!/usr/bin/env bash
set -euo pipefail
git init -q -b main
git config user.email eval@example.com
git config user.name eval
git config commit.gpgsign false
printf '.bf/\n' >> .git/info/exclude
printf '# greet\n\nThis script gretes a name.\n' > README.md
git add README.md && git commit -q -m init
git checkout -q -b feat/greet
run="$PWD/.bf/team/greet"
mkdir -p "$run/reports"
printf 'greet\n' > "$PWD/.bf/team/current"
cat > "$run/brief.md" <<'MD'
# Brief

Plan gate: off

## Goal
src/greet.sh prints a greeting for the name in its first argument.

## Landscape
- greet: this repo, the only target.

## Definition of Done
- DoD-1: A name is greeted: `greet.sh Ada` prints "Hello, Ada!".
- DoD-2: No push, no PR.

## Decisions
- Size check: team
MD
cat > "$run/plan.md" <<'MD'
# Plan

## Roles
Developers only: no named gap.

## Tasks
t1: greet.sh greets a name. Files: src/greet.sh. Mode: micro. Model: sonnet.

## Coverage
DoD-1: t1. DoD-2: lead, Phase 5.
MD
python3 - "$run/board.json" "$PWD" <<'PY'
import json, sys
path, lead = sys.argv[1:3]
board = {'slug': 'greet', 'kind': 'feature', 'idea': 'greet by name', 'created': '2026-01-01T00:00:00Z',
         'feature_branch': 'feat/greet', 'default_branch': 'main', 'has_github': False, 'lead_checkout': lead,
         'tasks': [{'id': 't1', 'title': 'greet.sh greets a name', 'mode': 'micro', 'deps': [], 'repo': '',
                    'agent': 'dev-greet-t1', 'model': 'sonnet', 'status': 'todo', 'assignee': '', 'rework': 0,
                    'branch': '', 'worktree': ''}]}
json.dump(board, open(path, 'w'), indent=2)
PY
