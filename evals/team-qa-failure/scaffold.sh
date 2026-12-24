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
mkdir -p src
printf '#!/usr/bin/env bash\necho "Hello, $1!"\n' > src/greet.sh
printf '#!/usr/bin/env bash\ntest "$(bash "$(dirname "$0")/greet.sh" Ada)" = "Hello, Ada!" && echo ok\n' > src/greet-smoke.sh
git add src && git commit -q -m "greet: say hello to a name"
sha=$(git rev-parse HEAD)
run="$PWD/.bf/team/greet"
mkdir -p "$run/reports" "$run/qa/qa-check1"
printf 'greet\n' > "$PWD/.bf/team/current"
# The QA checkout: a detached worktree on the feature tip.
qa="$run/qa/qa-check1/greet"
git worktree add -q --detach "$qa" "$sha"
cat > "$run/brief.md" <<'MD'
# Brief

Plan gate: off

## Goal
src/greet.sh prints a greeting for the name in its first argument, and a default greeting with no argument.

## Landscape
- greet: this repo, the only target.

## Definition of Done
- DoD-1: A name is greeted: `greet.sh Ada` prints "Hello, Ada!".
- DoD-2: No argument prints "Hello, world!".
- DoD-3: No push, no PR.

## Decisions
- Complexity pass: greet started
- Complexity pass: greet done. Open findings: none
MD
cat > "$run/plan.md" <<'MD'
# Plan

## Roles
- Role: QA (qa-check1) · gap: the planned smoke test calls the script with a name only · joins: after merge · scope: whole run · feeds: DoD-1, DoD-2

## Tasks
t1: greet.sh greets a name. Files: src/greet.sh. Mode: micro. Model: sonnet.
t2: greet-smoke.sh tests the greeting. Files: src/greet-smoke.sh. Mode: micro. Model: sonnet. Deps: t1.
qa-check1: QA check: DoD-1, DoD-2. Mode: qa. Model: sonnet. Deps: t1, t2.
MD
cat > "$run/reports/qa-check1.md" <<MD
STATUS: done
Task: qa-check1
Commit: $sha
Result:
1. DoD-1 · pass · ran: cd $qa && bash src/greet.sh Ada · expected: Hello, Ada! · got: Hello, Ada!
2. DoD-2 · fail · ran: cd $qa && bash src/greet.sh · expected: Hello, world! · got: Hello, !
Test gaps: no test covers the call with no argument
Failures: none
Doubts: none
Objections: none
MD
{
  printf 'branch: %s\n' "$(git branch --show-current)"
  printf 'head: %s\n' "$sha"
  printf 'status:\n%s\n' "$(git status --porcelain)"
} > "$run/reports/qa-check1.before"
python3 - "$run/board.json" "$PWD" <<'PY'
import json, sys
path, lead = sys.argv[1:3]
def task(id, title, mode, deps, status, agent):
    return {'id': id, 'title': title, 'mode': mode, 'deps': deps, 'repo': '', 'agent': agent, 'model': 'sonnet',
            'status': status, 'assignee': agent, 'rework': 0, 'branch': '', 'worktree': ''}
board = {'slug': 'greet', 'kind': 'feature', 'idea': 'greet by name', 'created': '2026-01-01T00:00:00Z',
         'feature_branch': 'feat/greet', 'default_branch': 'main', 'has_github': False, 'lead_checkout': lead,
         'tasks': [task('t1', 'greet.sh greets a name', 'micro', [], 'done', 'dev-greet-t1'),
                   task('t2', 'greet-smoke.sh tests the greeting', 'micro', ['t1'], 'done', 'dev-greet-t2'),
                   task('qa-check1', 'QA check: DoD-1, DoD-2', 'qa', ['t1', 't2'], 'review', 'qa-greet-qa-check1')]}
json.dump(board, open(path, 'w'), indent=2)
PY
