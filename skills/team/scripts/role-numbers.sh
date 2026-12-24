#!/usr/bin/env bash
# Times and counts per role for the retrospective of a bf:team run. Read-only.
# Usage: role-numbers.sh <run_dir>      # the folder with board.json and events.jsonl
# Output, one JSON line, times in seconds:
#   {"roles": [{"role": "developer", "tasks": 3, "dropped": 0, "rework": 1,
#               "task_time": {"seconds": 1200, "counted": ["t1"], "missing": ["t2"]},
#               "review_wait": {"seconds": 300, "counted": ["t1"], "missing": []},
#               "includes_pause": false}], "bad_lines": 0}
# Roles come in the order developer, product manager, researcher, QA, and a role with no task has no row.
# micro, quick, bug-fix and poc tasks are developer tasks.
# Task time runs from the first change to in_progress to the last change to done after it, so it holds
# review and rework. A review wait starts at each change to review and ends at the next status change
# of any kind, so it holds the lead's own review time. The log is read in file order and never sorted,
# because ts has whole seconds.
# counted lists the tasks with a known value, and seconds is the sum of those values, or null when none is known.
# missing lists the tasks that lack a value. A task can be in both lists for the review wait: one wait
# closed, and another is open, or the task went to done from a status other than review, or never reached review.
# A dropped task counts in tasks and dropped and has no time.
# includes_pause is true when an init event with resumed true lies inside a counted interval of that role.
# bad_lines counts lines that are not a JSON object, and status changes whose ts cannot be read. Blank lines do not count.
# Errors, as {"error": ..., "detail": ...} and exit 1: no_board (board.json is missing or not a JSON object
# with a tasks list), no_events (events.jsonl is missing). The board is checked first.
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "usage: role-numbers.sh <run_dir>" >&2
  exit 2
fi

RUN_DIR="$1" python3 -B - <<'PY'
import json, os, sys
from datetime import datetime

ROLES = ('developer', 'product manager', 'researcher', 'QA')
MODE_ROLE = {'research': 'researcher', 'product': 'product manager', 'qa': 'QA'}


def emit(obj):
    print(json.dumps(obj))


def fail(code, detail=''):
    emit({'error': code, 'detail': detail})
    sys.exit(1)


run = os.environ['RUN_DIR']
try:
    with open(os.path.join(run, 'board.json')) as f:
        board = json.load(f)
except (OSError, ValueError) as e:
    fail('no_board', str(e))
if not isinstance(board, dict) or not isinstance(board.get('tasks'), list) \
        or not all(isinstance(t, dict) and 'id' in t for t in board['tasks']):
    fail('no_board', 'board.json has no tasks list')
try:
    with open(os.path.join(run, 'events.jsonl')) as f:
        lines = f.read().splitlines()
except OSError as e:
    fail('no_events', str(e))

ids = {t['id'] for t in board['tasks']}
moves = {}    # task id -> [(line number, time, old, new)]
resumes = []  # line numbers of init events with resumed true
bad = 0
for n, line in enumerate(lines):
    if not line.strip():
        continue
    try:
        ev = json.loads(line)
    except ValueError:
        bad += 1
        continue
    if not isinstance(ev, dict):
        bad += 1
        continue
    ch = ev.get('changes')
    ch = ch if isinstance(ch, dict) else {}
    try:
        if ev.get('cmd') == 'init':
            if ch.get('resumed') is True:
                datetime.strptime(ev['ts'], '%Y-%m-%dT%H:%M:%SZ')
                resumes.append(n)
        elif ev.get('cmd') in ('set', 'merge'):
            pair = ch.get('status')
            if isinstance(pair, list) and len(pair) == 2 and pair[0] != pair[1] and ev.get('id') in ids:
                when = datetime.strptime(ev['ts'], '%Y-%m-%dT%H:%M:%SZ')
                moves.setdefault(ev['id'], []).append((n, when, pair[0], pair[1]))
    except (KeyError, TypeError, ValueError):
        bad += 1


def times(tid):
    """(task interval, closed review waits, review wait missed) for one task. An interval is (first line, last line, seconds)."""
    mv = moves.get(tid, [])
    task = None
    start = next((m for m in mv if m[3] == 'in_progress'), None)
    if start:
        end = next((m for m in reversed(mv) if m[3] == 'done' and m[0] > start[0]), None)
        if end:
            task = (start[0], end[0], (end[1] - start[1]).total_seconds())
    waits, missed = [], False
    for i, m in enumerate(mv):
        if m[3] == 'review':
            nxt = mv[i + 1] if i + 1 < len(mv) else None
            if nxt:
                waits.append((m[0], nxt[0], (nxt[1] - m[1]).total_seconds()))
            else:
                missed = True
    if any(m[3] == 'done' and m[2] != 'review' for m in mv) or not waits:
        missed = True
    return task, waits, missed


rows = {}
for t in board['tasks']:
    role = MODE_ROLE.get(t.get('mode'), 'developer')
    r = rows.setdefault(role, {'role': role, 'tasks': 0, 'dropped': 0, 'rework': 0,
                               'task_time': {'seconds': None, 'counted': [], 'missing': []},
                               'review_wait': {'seconds': None, 'counted': [], 'missing': []},
                               'includes_pause': False})
    r['tasks'] += 1
    rework = t.get('rework')
    r['rework'] += rework if isinstance(rework, int) and not isinstance(rework, bool) else 0
    if t.get('status') == 'dropped':
        r['dropped'] += 1
        continue
    task, waits, missed = times(t['id'])
    intervals = []
    if task:
        r['task_time']['counted'].append(t['id'])
        r['task_time']['seconds'] = (r['task_time']['seconds'] or 0) + task[2]
        intervals.append(task)
    else:
        r['task_time']['missing'].append(t['id'])
    if waits:
        r['review_wait']['counted'].append(t['id'])
        r['review_wait']['seconds'] = (r['review_wait']['seconds'] or 0) + sum(w[2] for w in waits)
        intervals += waits
    if missed:
        r['review_wait']['missing'].append(t['id'])
    if any(a < n < b for a, b, _ in intervals for n in resumes):
        r['includes_pause'] = True

for r in rows.values():
    for k in ('task_time', 'review_wait'):
        if r[k]['seconds'] is not None:
            r[k]['seconds'] = int(r[k]['seconds'])
emit({'roles': [rows[name] for name in ROLES if name in rows], 'bad_lines': bad})
PY
