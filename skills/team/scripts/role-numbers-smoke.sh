#!/usr/bin/env bash
# Smoke cases for role-numbers.sh against hand-written boards and event logs.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/role-numbers.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

pass=0
check() {
  if python3 -c "import json,sys; d=json.load(sys.stdin); sys.exit(0 if ($2) else 1)" <<<"$3"; then
    pass=$((pass + 1))
  else
    echo "FAIL: $1"; echo "  got: $3"; exit 1
  fi
}

n=0
# fixture <board tasks json>: a fresh run folder with that board, and the lines on stdin as events.jsonl.
fixture() {
  n=$((n + 1))
  mkdir -p "$tmp/$n"
  printf '{"slug": "s", "tasks": %s}\n' "$1" > "$tmp/$n/board.json"
  cat > "$tmp/$n/events.jsonl"
  echo "$tmp/$n"
}
# st <time> <cmd> <id> <old> <new>: one status change at 2026-01-01T<time>Z.
st() { printf '{"ts": "2026-01-01T%sZ", "cmd": "%s", "id": "%s", "changes": {"status": ["%s", "%s"]}, "result": null}\n' "$1" "$2" "$3" "$4" "$5"; }
task() { printf '{"id": "%s", "mode": "%s", "status": "%s", "rework": %s}' "$1" "${2:-micro}" "${3:-done}" "${4:-0}"; }

dir=$({ st 10:00:00 set t1 todo in_progress; st 10:20:00 set t1 in_progress review; st 10:25:00 merge t1 review "done"; } | fixture "[$(task t1)]")
out=$(bash "$SCRIPT" "$dir")
check "normal task: task time" "d['roles'][0]['task_time']=={'seconds':1500,'counted':['t1'],'missing':[]}" "$out"
check "normal task: review wait" "d['roles'][0]['review_wait']=={'seconds':300,'counted':['t1'],'missing':[]}" "$out"
check "normal task: one row, no pause, no bad lines" "len(d['roles'])==1 and d['roles'][0]['role']=='developer' and not d['roles'][0]['includes_pause'] and d['bad_lines']==0" "$out"

dir=$({ st 10:00:00 set t1 todo in_progress; st 10:10:00 set t1 in_progress review; st 10:12:00 set t1 review rework
  st 10:13:00 set t1 rework in_progress; st 10:20:00 set t1 in_progress review; st 10:21:00 set t1 review rework
  st 10:21:30 set t1 rework in_progress; st 10:30:00 set t1 in_progress review; st 10:31:00 merge t1 review "done"; } | fixture "[$(task t1 micro "done" 2)]")
out=$(bash "$SCRIPT" "$dir")
check "two rework rounds: rework" "d['roles'][0]['rework']==2" "$out"
check "two rework rounds: three waits summed" "d['roles'][0]['review_wait']=={'seconds':240,'counted':['t1'],'missing':[]}" "$out"
check "two rework rounds: task time" "d['roles'][0]['task_time']['seconds']==1860" "$out"

dir=$({ st 10:00:00 set t1 todo in_progress; st 10:10:00 set t1 in_progress "done"; } | fixture "[$(task t1)]")
out=$(bash "$SCRIPT" "$dir")
check "in_progress to done: has a task time" "d['roles'][0]['task_time']=={'seconds':600,'counted':['t1'],'missing':[]}" "$out"
check "in_progress to done: review wait missing" "d['roles'][0]['review_wait']=={'seconds':None,'counted':[],'missing':['t1']}" "$out"

dir=$({ st 10:00:00 set t1 todo in_progress; st 10:05:00 set t1 in_progress review; st 10:07:00 set t1 review rework
  st 10:20:00 set t1 rework "done"; } | fixture "[$(task t1 micro "done" 1)]")
out=$(bash "$SCRIPT" "$dir")
check "known wait, then rework to done: counted and missing" "d['roles'][0]['review_wait']=={'seconds':120,'counted':['t1'],'missing':['t1']}" "$out"

init='{"ts": "2026-01-01T%sZ", "cmd": "init", "id": null, "changes": {"resumed": %s, "kind": "feature"}, "result": null}\n'
dir=$({ st 10:00:00 set t1 todo in_progress; st 10:10:00 set t1 in_progress review
  # shellcheck disable=SC2059
  printf "$init" 10:11:00 true; st 10:12:00 merge t1 review "done"; } | fixture "[$(task t1)]")
out=$(bash "$SCRIPT" "$dir")
check "resume inside an interval: includes_pause" "d['roles'][0]['includes_pause'] is True" "$out"
dir=$({ st 10:00:00 set t1 todo in_progress; st 10:10:00 set t1 in_progress review; st 10:12:00 merge t1 review "done"
  # shellcheck disable=SC2059
  printf "$init" 10:20:00 true; printf "$init" 10:05:00 false; } | fixture "[$(task t1)]")
out=$(bash "$SCRIPT" "$dir")
check "resume outside every interval: no pause" "d['roles'][0]['includes_pause'] is False" "$out"

dir=$({ st 10:00:00 set t1 todo in_progress; st 10:05:00 set t1 in_progress dropped; } | fixture "[$(task t1 micro dropped)]")
out=$(bash "$SCRIPT" "$dir")
check "dropped task: counted in tasks and dropped" "d['roles'][0]['tasks']==1 and d['roles'][0]['dropped']==1" "$out"
check "dropped task: in no time list" "d['roles'][0]['task_time']=={'seconds':None,'counted':[],'missing':[]} and d['roles'][0]['review_wait']=={'seconds':None,'counted':[],'missing':[]}" "$out"

dir=$({ printf '{"ts": "2026-01-01T09:59:00Z", "cmd": "add", "id": "t1", "changes": {"id": "t1", "status": "todo"}, "result": null}\n'
  st 10:00:00 set t1 todo in_progress; st 10:01:00 set t1 in_progress in_progress; st 10:10:00 set t1 in_progress review
  st 10:12:00 merge t1 review "done"; } | fixture "[$(task t1)]")
out=$(bash "$SCRIPT" "$dir")
check "add with a string status and an equal pair change nothing" "d['roles'][0]['task_time']['seconds']==720 and d['roles'][0]['review_wait']['seconds']==120 and d['bad_lines']==0" "$out"

dir=$({ printf '{broken\n'; printf '42\n'; printf '\n'
  printf '{"ts": "yesterday", "cmd": "set", "id": "t1", "changes": {"status": ["todo", "in_progress"]}, "result": null}\n'
  st 10:00:00 set t1 todo in_progress; st 10:10:00 merge t1 in_progress "done"; } | fixture "[$(task t1)]")
out=$(bash "$SCRIPT" "$dir")
check "bad lines: three counted, the blank one not" "d['bad_lines']==3" "$out"
check "bad lines: the good lines still count" "d['roles'][0]['task_time']['seconds']==600" "$out"

dir=$({ st 10:00:00 set t1 todo review; st 10:07:00 merge t1 review "done"; } | fixture "[$(task t1)]")
out=$(bash "$SCRIPT" "$dir")
check "todo to review in one call: no task time" "d['roles'][0]['task_time']=={'seconds':None,'counted':[],'missing':['t1']}" "$out"
check "todo to review in one call: the wait counts" "d['roles'][0]['review_wait']=={'seconds':420,'counted':['t1'],'missing':[]}" "$out"

dir=$(printf '' | fixture "[$(task a micro), $(task b quick), $(task c bug-fix), $(task d poc), $(task e research), $(task f product), $(task g qa)]")
out=$(bash "$SCRIPT" "$dir")
check "roles: four modes are one developer row" "d['roles'][0]['role']=='developer' and d['roles'][0]['tasks']==4" "$out"
check "roles: own rows in a fixed order" "[(r['role'],r['tasks']) for r in d['roles'][1:]]==[('product manager',1),('researcher',1),('QA',1)]" "$out"
dir=$(printf '' | fixture "[$(task a micro), $(task g qa)]")
out=$(bash "$SCRIPT" "$dir")
check "roles: a role with no task has no row" "[r['role'] for r in d['roles']]==['developer','QA']" "$out"

dir=$(printf '' | fixture "[$(task t1 micro todo)]")
out=$(bash "$SCRIPT" "$dir")
check "no known value: seconds null" "d['roles'][0]['task_time']['seconds'] is None and d['roles'][0]['review_wait']['seconds'] is None" "$out"

mkdir -p "$tmp/noev" && printf '{"tasks": []}\n' > "$tmp/noev/board.json"
rc=0; out=$(bash "$SCRIPT" "$tmp/noev") || rc=$?
check "no log: no_events and exit 1" "d['error']=='no_events' and $rc==1" "$out"
mkdir -p "$tmp/nobo" && : > "$tmp/nobo/events.jsonl"
rc=0; out=$(bash "$SCRIPT" "$tmp/nobo") || rc=$?
check "no board: no_board and exit 1" "d['error']=='no_board' and $rc==1" "$out"
printf 'not json\n' > "$tmp/nobo/board.json"
rc=0; out=$(bash "$SCRIPT" "$tmp/nobo") || rc=$?
check "bad board: no_board and exit 1" "d['error']=='no_board' and $rc==1" "$out"

[ "$pass" -eq 25 ] || { echo "FAIL: expected 25 checks, ran $pass"; exit 1; }
echo "role-numbers-smoke: $pass passed"
