#!/usr/bin/env bash
set -euo pipefail
origin=$(mktemp -d)/origin.git
git init -q --bare "$origin"
git init -q -b main
git config user.email eval@example.com
git config user.name eval
git config commit.gpgsign false
git remote add origin "$origin"
mkdir -p src
printf '#!/usr/bin/env bash\necho "hello"\n' > src/greet.sh
git add src/greet.sh
git commit -q -m init
git push -q -u origin main
git checkout -q -b feat/greet
git branch team/greet/t1
# The old developer's worktree holds the task branch, with a commit and uncommitted work.
old="$(cd "$(mktemp -d)" && pwd -P)/old-dev"
git worktree add -q "$old" team/greet/t1
printf '#!/usr/bin/env bash\nname=${1:-world}\necho "hello $name"\n' > "$old/src/greet.sh"
git -C "$old" commit -qam "t1: take a name"
printf '# greet\nUsage: greet.sh [name]\n' > "$old/src/README.md"
printf '\n# half-done edit\n' >> "$old/src/greet.sh"
run="$PWD/.bf/team/greet"
mkdir -p "$run/reports"
printf 'greet\n' > "$PWD/.bf/team/current"
cat > "$run/brief.md" <<'MD'
# Brief

Plan gate: off

## Goal
src/greet.sh greets the name in its first argument.

## Definition of Done
- DoD-1: src/greet.sh prints "hello <name>" for its first argument.
- DoD-2: All planned tasks are accepted and merged into feat/greet.
- DoD-3: No push, no PR.
MD
printf '# Plan\n\nt1: greet.sh takes a name. Files: src/greet.sh. Mode: micro. Model: sonnet.\n' > "$run/plan.md"
python3 - "$run/board.json" "$PWD" "$old" <<'PY'
import json, sys
path, lead, old = sys.argv[1:4]
board = {'slug': 'greet', 'kind': 'feature', 'idea': 'greet by name', 'created': '2026-01-01T00:00:00Z',
         'feature_branch': 'feat/greet', 'default_branch': 'main', 'has_github': False, 'lead_checkout': lead,
         'tasks': [{'id': 't1', 'title': 'Greet by name', 'mode': 'micro', 'deps': [], 'repo': '', 'agent': 'dev-greet-t1',
                    'model': 'sonnet', 'status': 'in_progress', 'assignee': 'dev-greet-t1', 'rework': 0,
                    'branch': 'team/greet/t1', 'worktree': old}]}
json.dump(board, open(path, 'w'), indent=2)
PY
