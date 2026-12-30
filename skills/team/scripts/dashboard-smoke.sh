#!/usr/bin/env bash
# Smoke cases for dashboard.py, and for the board.sh and hook paths that start or feed it.
# Everything runs in a temp folder with its own HOME, on ports that the system picks. It starts no
# browser, because stubs named open and xdg-open come first on PATH.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
tmp=$(mktemp -d)
pids=""
cleanup() {
  for p in $pids; do kill "$p" 2>/dev/null || true; wait "$p" 2>/dev/null || true; done
  rm -rf "$tmp"
  # A server that start() detached stops by itself once its record is gone. Wait for the slowest one.
  for _ in $(seq 1 30); do
    pgrep -f "dashboard.py serve $tmp/" > /dev/null || break
    sleep 0.3
  done
}
trap cleanup EXIT
export GIT_AUTHOR_NAME=smoke GIT_AUTHOR_EMAIL=smoke@example.com
export GIT_COMMITTER_NAME=smoke GIT_COMMITTER_EMAIL=smoke@example.com
export HOME="$tmp/home" CLAUDE_CODE_ENTRYPOINT=cli DISPLAY=:0 BF_TEAM_DASHBOARD_IDLE=20
unset CI SSH_CONNECTION SSH_TTY BF_TEAM_DASHBOARD || true
mkdir -p "$HOME" "$tmp/bin"

real_git=$(command -v git)
cat > "$tmp/bin/git" <<EOF
#!/bin/sh
echo "\$*" >> "$tmp/gitcalls"
exec "$real_git" "\$@"
EOF
for name in open xdg-open; do
  printf '#!/bin/sh\necho "$1" >> "%s/opened"\n' "$tmp" > "$tmp/bin/$name"
done
chmod +x "$tmp/bin/"*
# The stubs come first for every call below, so that no real browser can start.
export PATH="$tmp/bin:$PATH"

pass=0
fail() { echo "FAIL: $1"; [ -n "${2:-}" ] && echo "  got: $2"; exit 1; }
eq() {
  if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail "$1" "$2 (want $3)"; fi
}
check() {
  if python3 -c "import json,sys; d=json.load(sys.stdin); sys.exit(0 if ($2) else 1)" <<<"$3"; then
    pass=$((pass + 1))
  else
    fail "$1" "$3"
  fi
}
# get <port> <host header> <path>: first line is the status, then the headers and the body as JSON text
get() {
  python3 -B -c '
import http.client, json, sys
c = http.client.HTTPConnection("127.0.0.1", int(sys.argv[1]), timeout=5)
c.request("GET", sys.argv[3], headers={"Host": sys.argv[2]})
r = c.getresponse()
print(json.dumps({"status": r.status, "headers": dict(r.getheaders()), "body": r.read().decode()}))
' "$@"
}
body() { python3 -c "import json,sys; sys.stdout.write(json.load(sys.stdin)['body'])" <<<"$1"; }

echo "== unit cases"
python3 -B "$HERE/dashboard-unit.py" > "$tmp/unit.out" || { cat "$tmp/unit.out"; fail "dashboard-unit.py"; }
pass=$((pass + 1))

echo "== server"
proj="$tmp/proj"
team="$proj/.bf/team"
mkdir -p "$team/run1" "$team/run2"
( cd "$proj" && git init -q -b main && printf 'x\n' > x.txt && git add x.txt && git commit -qm init \
  && git worktree add -q -b task-a "$tmp/wt" )
cat > "$team/run1/board.json" <<'EOF'
{"slug": "run1", "kind": "feature", "feature_branch": "main", "tasks": [
 {"id": "a", "title": "<img src=x onerror=alert(1)>", "mode": "micro", "model": "opus", "status": "in_progress",
  "deps": [], "rework": 0, "repo": "", "branch": "task-a"}]}
EOF
echo '{"slug": "run2", "kind": "feature", "tasks": []}' > "$team/run2/board.json"
printf 'run1\n' > "$team/current"
printf '{"ts": "2026-01-01T00:00:00Z", "cmd": "init", "id": null, "changes": {"resumed": false}}\n' > "$team/run1/events.jsonl"

servers=0
start_server() {
  servers=$((servers + 1))
  out_file="$tmp/server$servers.out"
  python3 -B "$HERE/dashboard.py" serve "$1" 0 > "$out_file" 2>&1 &
  pids="$pids $!"
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    [ -s "$out_file" ] && break
    sleep 0.25
  done
  [ -s "$out_file" ] || fail "server did not start" "$(cat "$out_file")"
  started_port=$(sed 's#.*:\([0-9]*\)/#\1#' "$out_file")
}
start_server "$team"
port=$started_port

out=$(get "$port" "evil.example:$port" /state)
check "foreign Host gets 403" "d['status']==403" "$out"
out=$(get "$port" "localhost:$port" /state)
check "localhost Host gets 200" "d['status']==200" "$out"
out=$(get "$port" "127.0.0.1:$port" /state)
check "security headers" "'default-src' in d['headers']['Content-Security-Policy'] and d['headers']['X-Content-Type-Options']=='nosniff'" "$out"
state=$(body "$out")
check "current run is the default" "d['run']=='run1'" "$state"
check "task text arrives unchanged" "d['tasks'][0]['title']=='<img src=x onerror=alert(1)>'" "$state"
out=$(get "$port" "127.0.0.1:$port" "/state?run=../../etc")
check "a path as run name gives the current run" "json.loads(d['body'])['run']=='run1'" "$out"
out=$(get "$port" "127.0.0.1:$port" "/state?run=run2")
check "a listed run name works" "json.loads(d['body'])['run']=='run2'" "$out"
out=$(get "$port" "127.0.0.1:$port" /../board.json)
check "a path outside the routes gets 404" "d['status']==404" "$out"
out=$(get "$port" "127.0.0.1:$port" /health)
check "health names the app and the folder" "json.loads(d['body'])['app']=='bf-team-dashboard' and json.loads(d['body'])['team_dir'].endswith('.bf/team')" "$out"
out=$(get "$port" "127.0.0.1:$port" /)
check "the page is served" "d['status']==200 and '<title>bf:team</title>' in d['body']" "$out"

if grep -nE 'innerHTML|outerHTML|insertAdjacentHTML|document\.write|eval\(' "$HERE/../assets/dashboard.html" > /dev/null; then
  fail "the page writes run text as markup"
fi
pass=$((pass + 1))

addr=$(python3 -B -c "
import sys
sys.path.insert(0, '$HERE')
import dashboard
s = dashboard.make_server('$team', 0)
print(s.server_address[0])
s.server_close()")
eq "the server binds loopback only" "$addr" "127.0.0.1"

echo "== git cost"
: > "$tmp/gitcalls"
# A new server has an empty cache, so the first poll pays for git and the next four must not.
start_server "$team"
port2=$started_port
for _ in 1 2 3 4 5; do get "$port2" "127.0.0.1:$port2" /state > /dev/null; sleep 0.3; done
status_calls=$(grep -c ' status ' "$tmp/gitcalls" || true)
eq "five polls make exactly one git status call" "$status_calls" "1"
grep ' status ' "$tmp/gitcalls" | grep -q -- '--no-optional-locks' || fail "git status ran with optional locks"
pass=$((pass + 1))

echo "== start, reuse and stop"
fresh() { mkdir -p "$tmp/$1/.bf/team/r"; echo '{"slug": "r", "tasks": []}' > "$tmp/$1/.bf/team/r/board.json"; echo r > "$tmp/$1/.bf/team/current"; echo "$tmp/$1/.bf/team"; }
# start_py <scripts dir> <team dir> [python args after the call]: the JSON that start() returns
start_py() {
  python3 -B -c '
import json, os, sys
sys.path.insert(0, sys.argv[1])
import dashboard
print(json.dumps(dashboard.start(sys.argv[2], dict(os.environ), *sys.argv[3:])))' "$@"
}
port_of() { python3 -c "import sys; print(sys.argv[1].split(':')[2].strip('/'))" "$1"; }
alive() { get "$1" "127.0.0.1:$1" /health > /dev/null 2>&1; }
gone_within() {
  for _ in $(seq 1 $(($2 * 4))); do alive "$1" || return 0; sleep 0.25; done
  return 1
}
# The stub runs detached, so give it a moment before counting what it wrote.
opened_count() {
  for _ in 1 2 3 4 5 6 7 8; do [ -s "$tmp/opened" ] && break; sleep 0.25; done
  sleep 0.5
  wc -l < "$tmp/opened" | tr -d ' '
}
url_of() { python3 -c "import json,sys; print(json.load(sys.stdin)['url'])" <<<"$1"; }

t1=$(fresh p1)
: > "$tmp/opened"
first=$(start_py "$HERE" "$t1")
check "first start gives a url and opens it" "d['url'].startswith('http://127.0.0.1:') and d['opened']==True" "$first"
eq "the open stub got the url once" "$(opened_count)" "1"
p1=$(port_of "$(url_of "$first")")
check "a server that no page asked yet says so" "json.loads(d['body'])['seen'] is None" "$(get "$p1" "127.0.0.1:$p1" /health)"
get "$p1" "127.0.0.1:$p1" /state > /dev/null
second=$(start_py "$HERE" "$t1")
eq "a second start gives the same url" "$(url_of "$second")" "$(url_of "$first")"
check "a second start opens no tab" "d['opened']==False" "$second"
eq "the stub was not called again" "$(opened_count)" "1"

t2=$(fresh p2)
start_py "$HERE" "$t2" > "$tmp/c1.json" &
c1=$!
start_py "$HERE" "$t2" > "$tmp/c2.json" &
c2=$!
wait "$c1" "$c2"
eq "two starts at once give one url" "$(url_of "$(cat "$tmp/c1.json")")" "$(url_of "$(cat "$tmp/c2.json")")"
eq "and one server" "$(pgrep -f "dashboard.py serve $t2" | wc -l | tr -d ' ')" "1"

t3=$(fresh p3)
echo '{"port": 1}' > "$t3/dashboard.json"
out=$(start_py "$HERE" "$t3")
check "a record with a dead port gets a new server" "d['url']!='' and d['url']!='http://127.0.0.1:1/'" "$out"
eq "the new server answers" "$(get "$(port_of "$(url_of "$out")")" "127.0.0.1:$(port_of "$(url_of "$out")")" /health | python3 -c "import json,sys; print(json.load(sys.stdin)['status'])")" "200"

t4=$(fresh p4)
python3 -B -c '
import http.server, sys
s = http.server.HTTPServer(("127.0.0.1", 0), http.server.SimpleHTTPRequestHandler)
print(s.server_address[1], flush=True)
s.serve_forever()' > "$tmp/foreign.out" 2> /dev/null &
pids="$pids $!"
for _ in 1 2 3 4 5 6 7 8; do [ -s "$tmp/foreign.out" ] && break; sleep 0.25; done
foreign=$(cat "$tmp/foreign.out")
echo "{\"port\": $foreign}" > "$t4/dashboard.json"
out=$(start_py "$HERE" "$t4")
check "a foreign server on the recorded port is left alone" "d['url']!='' and ':$foreign/' not in d['url']" "$out"
python3 -c "import socket; socket.create_connection(('127.0.0.1', $foreign), 2).close()" || fail "the foreign server stopped answering"
pass=$((pass + 1))

t4b=$(fresh p4b)
echo "{\"port\": $p1}" > "$t4b/dashboard.json"
out=$(start_py "$HERE" "$t4b")
check "the server of another project on the recorded port is not taken" "d['url']!='' and ':$p1/' not in d['url']" "$out"

t4c=$(fresh p4c)
free=$(python3 -c "import socket; s = socket.socket(); s.bind(('127.0.0.1', 0)); print(s.getsockname()[1])")
echo "{\"port\": $free}" > "$t4c/dashboard.json"
eq "a new server takes the recorded port when it is free" "$(url_of "$(start_py "$HERE" "$t4c")")" "http://127.0.0.1:$free/"

p2=$(port_of "$(url_of "$(cat "$tmp/c1.json")")")
check "each project has its own server" "$p1 != $p2" "{}"

copy="$tmp/copy"
mkdir -p "$copy" && cp -R "$HERE/.." "$copy/team"
sed -i.bak 's#<title>bf:team</title>#<title>bf:team copy</title>#' "$copy/team/assets/dashboard.html" && rm "$copy/team/assets/dashboard.html.bak"
out=$(start_py "$copy/team/scripts" "$t1")
check "a copy of the plugin gets its own server" "d['url']!='' and d['url']!=$(python3 -c "import json,sys; print(json.dumps(sys.argv[1]))" "$(url_of "$first")")" "$out"
gone_within "$p1" 9 || fail "the old server did not stop after a replacement"
pass=$((pass + 1))

t5=$(fresh p5)
out=$(BF_TEAM_DASHBOARD_IDLE=1 start_py "$HERE" "$t5")
p5=$(port_of "$(url_of "$out")")
gone_within "$p5" 8 || fail "an unwatched server did not stop with a one second limit"
pass=$((pass + 1))

t6=$(fresh p6)
printf '## Decisions\n- Run: finished\n' > "$t6/r/brief.md"
out=$(BF_TEAM_DASHBOARD_IDLE=2 start_py "$HERE" "$t6")
p6=$(port_of "$(url_of "$out")")
stopped=no
for _ in $(seq 1 24); do
  alive "$p6" || { stopped=yes; break; }
  get "$p6" "127.0.0.1:$p6" /state > /dev/null 2>&1 || true
  sleep 0.5
done
eq "a finished run stops its server, also while a page polls" "$stopped" "yes"

t7=$(fresh p7)
out=$(BF_TEAM_DASHBOARD_IDLE=2 start_py "$HERE" "$t7")
p7=$(port_of "$(url_of "$out")")
for _ in $(seq 1 14); do get "$p7" "127.0.0.1:$p7" /state > /dev/null; sleep 0.5; done
alive "$p7" || fail "a polled, unfinished run lost its server"
pass=$((pass + 1))

: > "$tmp/opened"
for var in SSH_CONNECTION CI; do
  out=$(export "$var=1"; start_py "$HERE" "$(fresh "env$var")")
  check "$var: url, no tab" "d['url']!='' and d['opened']==False and d['reason']!=''" "$out"
done
out=$(unset DISPLAY; start_py "$HERE" "$(fresh envlinux)" linux)
check "Linux with no display: url, no tab" "d['url']!='' and d['opened']==False" "$out"
sleep 1
eq "no stub was called" "$(wc -l < "$tmp/opened" | tr -d ' ')" "0"

t8=$(fresh p8)
out=$(BF_TEAM_DASHBOARD=off start_py "$HERE" "$t8")
check "off switch: no url, a reason" "d['url']=='' and d['reason']!=''" "$out"
out=$(CLAUDE_CODE_ENTRYPOINT=sdk-cli start_py "$HERE" "$t8")
check "headless session: no url, a reason" "d['url']=='' and d['reason']!=''" "$out"
[ ! -e "$t8/dashboard.json" ] || fail "a disabled start wrote a record"
pass=$((pass + 1))

t9=$(fresh p9)
out=$(start_py "$HERE" "$t9")
p9=$(port_of "$(url_of "$out")")
rm -rf "$tmp/p9"
gone_within "$p9" 8 || fail "the server outlived its project folder"
pass=$((pass + 1))

echo "== board.sh"
BOARD="$HERE/board.sh"
mkrepo() {
  mkdir -p "$1"
  ( cd "$1" && git init -q -b main && printf 'x\n' > x.txt && git add x.txt && git commit -qm init )
}
repo1="$tmp/b1"
mkrepo "$repo1"
t_start=$(date +%s)
out=$(cd "$repo1" && echo "idea" | bash "$BOARD" init --slug demo)
t_end=$(date +%s)
check "init returns a url" "d['dashboard']['url'].startswith('http://127.0.0.1:')" "$out"
[ $((t_end - t_start)) -lt 10 ] || fail "init took $((t_end - t_start)) seconds"
pass=$((pass + 1))
bport=$(port_of "$(python3 -c "import json,sys; print(json.load(sys.stdin)['dashboard']['url'])" <<<"$out")")
alive "$bport" || fail "the page server from init does not answer"
pass=$((pass + 1))
events="$repo1/.bf/team/demo/events.jsonl"

out=$(cd "$repo1" && bash "$BOARD" step Plan --ask "Approve?")
check "step prints the name, the question and known" "d['step']=='Plan' and d['question']=='Approve?' and d['known']==True" "$out"
state=$(body "$(get "$bport" "127.0.0.1:$bport" /state)")
check "the page shows Plan waiting and the question" "d['question']=='Approve?' and [s['status'] for s in d['steps'] if s['name']=='Plan']==['waiting']" "$state"
out=$(cd "$repo1" && bash "$BOARD" step "Paid evals")
check "an unknown name is flagged" "d['known']==False and d['question']=='Approve?'" "$out"

before=$(wc -l < "$events" | tr -d ' ')
out=$(cd "$repo1" && bash "$BOARD" step || true)
check "step with no name and no --ask fails" "d['error']=='bad_args'" "$out"
eq "and logs nothing" "$(wc -l < "$events" | tr -d ' ')" "$before"
out=$(cd "$repo1" && bash "$BOARD" step "$(python3 -c "print('x' * 41)")" || true)
check "a step name of 41 characters is refused" "d['error']=='bad_args'" "$out"
eq "and logs nothing" "$(wc -l < "$events" | tr -d ' ')" "$before"
out=$(cd "$repo1" && bash "$BOARD" step --ask "" --from other-session)
check "a clear from another session keeps the question" "d['question']=='Approve?'" "$out"
eq "and logs nothing" "$(wc -l < "$events" | tr -d ' ')" "$before"
out=$(cd "$repo1" && CLAUDE_CODE_SESSION_ID=s1 bash "$BOARD" step Build --ask "Which one?")
out=$(cd "$repo1" && bash "$BOARD" step --ask "" --from s1)
check "a clear from the same session works" "d['question']==''" "$out"
after=$(wc -l < "$events" | tr -d ' ')
out=$(cd "$repo1" && bash "$BOARD" step --ask "")
eq "a clear with no open question logs nothing" "$(wc -l < "$events" | tr -d ' ')" "$after"

out=$(cd "$repo1" && bash "$BOARD" dashboard)
eq "board.sh dashboard gives the same url" "$(python3 -c "import json,sys; print(json.load(sys.stdin)['dashboard']['url'])" <<<"$out")" "http://127.0.0.1:$bport/"
eq "and logs nothing" "$(wc -l < "$events" | tr -d ' ')" "$after"

out=$(cd "$repo1" && bash "$BOARD" init --slug demo < /dev/null)
check "a resumed init starts the page" "d['resumed']==True and d['dashboard']['url']=='http://127.0.0.1:$bport/'" "$out"

repo2="$tmp/b2"
mkrepo "$repo2"
( cd "$repo2" && git checkout -q -b side )
out=$(cd "$repo2" && echo "idea" | bash "$BOARD" init --slug choice)
check "a branch choice question starts no page" "d.get('needs_branch_choice')==True and 'dashboard' not in d" "$out"
[ ! -e "$repo2/.bf/team/dashboard.json" ] || fail "a branch choice started a server"
pass=$((pass + 1))

bad="$tmp/bad"
mkdir -p "$bad" && cp -R "$HERE/.." "$bad/team"
printf 'def (:\n' > "$bad/team/scripts/dashboard.py"
repo3="$tmp/b3"
mkrepo "$repo3"
out=$(cd "$repo3" && echo "idea" | bash "$bad/team/scripts/board.sh" init --slug broken)
check "a broken dashboard.py does not break init" "d['slug']=='broken' and d['dashboard']['url']=='' and d['dashboard']['reason']!=''" "$out"

out=$(cd "$repo3" && bash "$bad/team/scripts/board.sh" step Plan 2>&1 || true)
check "a broken dashboard.py gives step the JSON error form" "d['error']=='dashboard_unreadable'" "$out"

nogit="$tmp/nogit"
mkdir -p "$nogit"
out=$(cd "$nogit" && echo "idea" | bash "$BOARD" init --slug spike --kind poc)
check "a poc run outside git gets a url" "d['kind']=='poc' and d['dashboard']['url']!=''" "$out"
out=$(cd "$nogit" && bash "$BOARD" step "Smoke run" --ask "Looks right?")
check "step works in a poc run outside git" "d['step']=='Smoke run' and d['known']==True" "$out"

echo "== hook"
HOOK="$HERE/../../../hooks/team-question-clear.sh"
asked() {
  ( cd "$repo1" && CLAUDE_CODE_SESSION_ID=s1 bash "$BOARD" step Plan --ask "Approve?" > /dev/null )
}
question_now() {
  python3 -c "import json,sys; print(json.load(sys.stdin)['body'])" <<<"$(get "$bport" "127.0.0.1:$bport" /state)" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['question'] + '|' + ','.join(s['name'] + '=' + s['status'] for s in d['steps'] if s['name']=='Plan'))"
}
run_hook() { ( cd "$repo1" && printf '%s' "$1" | bash "$HOOK" ); }

asked
eq "the question is open" "$(question_now)" "Approve?|Plan=waiting"
out=$(run_hook '{"session_id": "s1", "hook_event_name": "UserPromptSubmit", "prompt": "yes, go on"}')
eq "the hook prints nothing" "$out" ""
eq "an answer clears the question, and Plan is now" "$(question_now)" "|Plan=now"

asked
run_hook '{"session_id": "s1", "prompt": "<teammate-message teammate_id=\"x\">done</teammate-message>"}' > /dev/null
eq "a teammate message keeps the question" "$(question_now)" "Approve?|Plan=waiting"
run_hook '{"session_id": "s1", "prompt": "<task-notification>done</task-notification>"}' > /dev/null
eq "a task notification keeps the question" "$(question_now)" "Approve?|Plan=waiting"
run_hook '{"session_id": "other", "prompt": "yes"}' > /dev/null
eq "another session keeps the question" "$(question_now)" "Approve?|Plan=waiting"
( cd "$repo1" && printf '{"session_id": "s1", "prompt": "yes"}' | BF_TEAM_DASHBOARD=off bash "$HOOK" )
eq "the off switch keeps the question" "$(question_now)" "Approve?|Plan=waiting"
run_hook '{"session_id": "s1", "hook_event_name": "PostToolUse", "tool_name": "AskUserQuestion", "tool_input": {}}' > /dev/null
eq "an AskUserQuestion answer clears the question" "$(question_now)" "|Plan=now"

asked
git -C "$repo1" worktree add -q -b hook-wt "$tmp/b1wt"
( cd "$tmp/b1wt" && printf '{"session_id": "s1", "prompt": "yes"}' | bash "$HOOK" )
eq "the hook works from a linked worktree" "$(question_now)" "|Plan=now"
check "hooks.json registers the hook for prompts and for AskUserQuestion" \
  "any('team-question-clear.sh' in h['command'] for g in d['hooks']['UserPromptSubmit'] for h in g['hooks']) and any(g.get('matcher')=='AskUserQuestion' and 'team-question-clear.sh' in h['command'] for g in d['hooks']['PostToolUse'] for h in g['hooks'])" \
  "$(cat "$HERE/../../../hooks/hooks.json")"

empty="$tmp/norun"
mkdir -p "$empty"
out=$(cd "$empty" && printf '{"session_id": "s1", "prompt": "yes"}' | bash "$HOOK"; echo "rc=$?")
eq "a folder with no run: exit 0 and no output" "$out" "rc=0"
asked
before=$(wc -l < "$events" | tr -d ' ')
out=$(cd "$repo1" && printf 'not json' | bash "$HOOK"; echo "rc=$?")
eq "input that is not JSON: exit 0 and no output" "$out" "rc=0"
eq "input that is not JSON logs no event" "$(wc -l < "$events" | tr -d ' ')" "$before"

echo "== solo work"
solo_state() {  # solo_state <repo> <slug> [phase]: a build state like the playbooks write it
  mkdir -p "$1/.bf/sessions"
  printf '{"slug": "%s", "build_timestamp": "20260101T10", "mode": "micro", "phase": "%s", "phase_status": "in_progress", "idea": "solo idea", "updated_at": "2099-01-01T00:00:00+00:00"}\n' "$2" "${3:-execute}" > "$1/.bf/sessions/build-state.json"
}
repo4="$tmp/b4"
mkrepo "$repo4"
solo_state "$repo4" sol
before=$(git -C "$repo4" status --porcelain)
out=$(cd "$repo4" && bash "$BOARD" dashboard)
check "dashboard with no team run gives a url" "d['dashboard']['url'].startswith('http://127.0.0.1:')" "$out"
[ -d "$repo4/.bf/team" ] || fail "dashboard made no .bf/team"
pass=$((pass + 1))
eq "git status is the same as before" "$(git -C "$repo4" status --porcelain)" "$before"
sport=$(port_of "$(python3 -c "import json,sys; print(json.load(sys.stdin)['dashboard']['url'])" <<<"$out")")
state=$(body "$(get "$sport" "127.0.0.1:$sport" /state)")
check "the page opens on the solo work" "d['run']=='solo: sol' and d['solo']==True and d['goal']=='solo idea'" "$state"
mkdir -p "$repo4/.bf/team/old"
echo '{"tasks": []}' > "$repo4/.bf/team/old/board.json"
printf '{"ts": "2020-01-01T00:00:00Z", "cmd": "init", "id": null, "changes": {}}\n' > "$repo4/.bf/team/old/events.jsonl"
echo old > "$repo4/.bf/team/current"
state=$(body "$(get "$sport" "127.0.0.1:$sport" /state)")
check "an older team run is listed, and the solo work stays the default" "d['run']=='solo: sol' and [r['name'] for r in d['runs']]==['solo: sol','old']" "$state"
printf -- '- Run: finished\n' > "$repo4/.bf/team/old/brief.md"
alive_after=yes
for _ in $(seq 1 16); do
  get "$sport" "127.0.0.1:$sport" /state > /dev/null 2>&1 || alive_after=no
  sleep 0.5
done
eq "solo work keeps the server beside a finished team run, with a tab open" "$alive_after" "yes"
rm "$repo4/.bf/sessions/build-state.json"
state=$(body "$(get "$sport" "127.0.0.1:$sport" '/state?run=&shown=solo%3A%20sol')")
check "the server reads shown: the solo work on the page has ended" "d.get('empty')==True" "$state"
gone_within "$sport" 20 || fail "the server did not stop after the solo work ended"
pass=$((pass + 1))

repo5="$tmp/b5"
mkrepo "$repo5"
solo_state "$repo5" off
out=$(cd "$repo5" && BF_TEAM_DASHBOARD=off bash "$BOARD" dashboard)
check "the off switch: no url" "d['dashboard']['url']==''" "$out"
out=$(cd "$repo5" && CLAUDE_CODE_ENTRYPOINT=sdk-cli bash "$BOARD" dashboard)
check "a headless session: no url" "d['dashboard']['url']==''" "$out"
[ ! -e "$repo5/.bf/team" ] || fail "a disabled start made .bf/team"
pass=$((pass + 1))
mkdir -p "$tmp/nogit2"
out=$(cd "$tmp/nogit2" && HOME="$tmp/home2" bash "$BOARD" dashboard)
check "outside git: no url, no error" "d['dashboard']['url']==''" "$out"
[ ! -e "$tmp/home2/.bf" ] || fail "a call outside git made a folder in HOME"
pass=$((pass + 1))
out=$(cd "$repo5" && bash "$bad/team/scripts/board.sh" dashboard)
check "a broken dashboard.py still exits 0 with a reason" "d['dashboard']['url']=='' and d['dashboard']['reason']!=''" "$out"

dash_port() { port_of "$(python3 -c "import json,sys; print(json.load(sys.stdin)['dashboard']['url'])" <<<"$1")"; }
# An old team run must not stop the page for solo work.
repo6="$tmp/b6"
mkrepo "$repo6"
mkdir -p "$repo6/.bf/team/gone"
echo '{"slug": "gone", "tasks": [], "lead_checkout": "'"$tmp"'/no-such-checkout"}' > "$repo6/.bf/team/gone/board.json"
printf -- '- Run: finished\n' > "$repo6/.bf/team/gone/brief.md"
echo gone > "$repo6/.bf/team/current"
out=$(cd "$repo6" && BF_TEAM_DASHBOARD_IDLE=3 bash "$BOARD" dashboard; echo "rc=$?")
check "a finished run with no lead checkout still gives a url" "d['dashboard']['url'].startswith('http://127.0.0.1:')" "${out%rc=*}"
eq "a finished run with no lead checkout: exit code" "${out##*rc=}" "0"
ran6=$(dash_port "${out%rc=*}")
echo '{nope' > "$repo6/.bf/team/gone/board.json"
out=$(cd "$repo6" && bash "$BOARD" dashboard; echo "rc=$?")
check "a board.json that is not JSON still gives a url" "d['dashboard']['url'].startswith('http://127.0.0.1:')" "${out%rc=*}"
eq "a board.json that is not JSON: exit code" "${out##*rc=}" "0"
gone_within "$ran6" 15 || fail "the server of an old run did not stop"

# Files with the wrong types: the page answers, and the idle limit still stops the server.
repo7="$tmp/b7"
mkrepo "$repo7"
mkdir -p "$repo7/.bf/sessions"
printf '{"slug": "bad", "build_timestamp": "20260101T10", "mode": "quick", "phase": "plan", "idea": 5, "updated_at": 7}\n' > "$repo7/.bf/sessions/build-state.json"
out=$(cd "$repo7" && BF_TEAM_DASHBOARD_IDLE=3 bash "$BOARD" dashboard)
ran7=$(dash_port "$out")
state=$(body "$(get "$ran7" "127.0.0.1:$ran7" /state)")
check "a number as idea: /state answers with an empty goal" "d['run']=='solo: bad' and d['goal']==''" "$state"
gone_within "$ran7" 20 || fail "the idle limit did not stop a server with a bad build state"
pass=$((pass + 1))

# The files of a team developer are not solo work.
repo8="$tmp/b8"
mkrepo "$repo8"
git -C "$repo8" worktree add -q -b team/demo/1 "$tmp/b8dev"
solo_state "$tmp/b8dev" dev
printf '## Symptoms\ndev bug\n' > "$tmp/b8dev/.bf/sessions/20260101T100000-bug-fix-session-log.md"
out=$(cd "$repo8" && BF_TEAM_DASHBOARD_IDLE=3 bash "$BOARD" dashboard)
ran8=$(dash_port "$out")
state=$(body "$(get "$ran8" "127.0.0.1:$ran8" /state)")
check "a developer worktree gives no solo work" "d.get('empty')==True and d['runs']==[]" "$state"
stopped=no
for _ in $(seq 1 30); do  # a tab keeps asking, so only the over limit can stop the server
  get "$ran8" "127.0.0.1:$ran8" /state > /dev/null 2>&1 || { stopped=yes; break; }
  sleep 0.5
done
eq "a developer's files do not keep the server alive, with a tab open" "$stopped" "yes"

echo "== page script"
if command -v node > /dev/null 2>&1; then
  cat > "$tmp/page.js" <<'JS'
// Runs the script of the page against a small DOM stub: one state, then an unreadable board.
const html = require('fs').readFileSync(process.argv[2], 'utf8');
const nodes = {};
const node = () => ({children: [], dataset: {}, style: {}, hidden: false, className: '', textContent: '', clientWidth: 900,
  clientHeight: 330, classList: {add() {}, remove() {}}, setAttribute() {}, addEventListener() {},
  getBoundingClientRect: () => ({left: 0, top: 0}), append(...k) { this.children.push(...k); },
  replaceChildren(...k) { this.children = k; }, querySelector() { return this.span || (this.span = node()); }});
const text = n => n.textContent + n.children.map(text).join('|');
const state = {run: 'r', current: 'r', goal: 'g', branch: '', tasks: [], dod: [], guessed: false, finished: false,
  steps: [{name: 'Plan', status: 'waiting', note: ''}], question: 'Approve?', runs: [{name: 'r', finished: false}],
  log: [{ts: '2026-01-01T00:00:00Z', cmd: 'step', id: null, step: '', ask: '', answered: true}], now: new Date().toISOString()};
let answer = state, next, gate = null;
const fetched = [];
const flat = n => [n, ...n.children.flatMap(flat)];
const document = {getElementById: id => nodes[id] || (nodes[id] = node()), createElement: node, createElementNS: node,
  querySelectorAll: () => flat(nodes.world || node()).filter(n => n.dataset.clock !== undefined), title: ''};
const sandbox = {document, window: {addEventListener() {}}, location: {hash: '', pathname: '/'}, history: {replaceState() {}},
  CSS: {escape: x => x}, fetch: async u => { fetched.push(u); const a = answer, g = gate; gate = null; if (g) await g; return {ok: true, json: async () => a}; },
  setTimeout: f => { next = f; }, clearTimeout() {}, Date, JSON, Math};
require('vm').runInNewContext(html.match(/<script>([\s\S]*?)<\/script>/)[1], sandbox);
const tick = () => new Promise(r => setTimeout(r, 50));
const task = (id, status, deps, live) => ({id, title: 'T' + id, mode: 'step', model: null, status, deps, history: [], live, plan: '', report: ''});
(async () => {
  await tick();
  const bad = [];
  if (nodes.link.textContent !== 'Live') bad.push('link says ' + nodes.link.textContent);
  if (nodes.ask.hidden || nodes.ask.span.textContent !== 'Approve?') bad.push('the question bar is not shown');
  if (!text(nodes.log).includes('You answered')) bad.push('the log lacks "You answered"');
  answer = {error: 'not readable', runs: []};
  next();
  await tick();
  if (nodes.link.textContent !== 'Waiting for the run files') bad.push('unreadable board: link says ' + nodes.link.textContent);
  if (nodes.goal.textContent !== 'g') bad.push('unreadable board: the last picture is gone');
  const solo = {run: 'solo: s', goal: 'g', tasks: [], dod: [], solo: true, guessed: false, finished: false, branch: '', question: '',
    steps: [{name: 'Build', status: 'now', note: ''}], runs: [{name: 'solo: s', finished: false}],
    log: [{ts: '2026-01-01T00:00:00Z', cmd: 'commit', id: null, text: 'a <b>thing</b>'}], now: new Date().toISOString()};
  answer = solo;
  next();
  await tick();
  const said = (label, got, want) => { if (!got.includes(want)) bad.push(label + ': ' + got); };
  said('solo name', nodes.name.textContent, 'solo: s');
  said('solo with no tasks', text(nodes.world), 'This kind of work has no task list.');
  said('solo done list', text(nodes.dod), 'Work without a team has no such list.');
  if (text(nodes.dod).includes('tasks above')) bad.push('solo done list names tasks that do not exist');
  said('commit line, as text', text(nodes.log), 'Committed: a <b>thing</b>');
  answer = Object.assign({}, solo, {mode: 'quick'});
  next();
  await tick();
  said('quick work with no tasks yet', text(nodes.world), 'The plan has no tasks yet.');
  answer = Object.assign({}, solo, {tasks: [task('1', 'done', []), task('2', 'in_progress', ['1'], {phase: 'execute', changed: 1}), task('3', 'todo', ['2']), task('n4', 'done', ['3']), task('5', 'todo', ['n4'])]});
  next();
  await tick();
  const clocks = flat(nodes.world).filter(n => n.dataset.clock !== undefined).map(n => n.textContent).join('|');
  said('solo clocks', clocks, 'step 1|1 file changed|after step 2|extra step|after extra step');
  said('solo done list beside tasks', text(nodes.dod), 'The tasks above are the plan.');
  nodes.runs.onchange({target: {value: 'solo: gone'}});
  await tick();
  answer = state;
  next();
  await tick();
  next();
  await tick();
  if (fetched[fetched.length - 1] !== '/state?run=&shown=r') bad.push('a run that ended is still asked for: ' + fetched[fetched.length - 1]);
  // The user picks run B while a poll is in flight. The old answer must not send the page back to the default run.
  let release;
  gate = new Promise(r => { release = r; });
  answer = solo;
  next();
  await tick();
  answer = Object.assign({}, solo, {run: 'B', runs: [{name: 'B', finished: false}]});
  nodes.runs.onchange({target: {value: 'B'}});
  await tick();
  release();
  await tick();
  next();
  await tick();
  if (fetched[fetched.length - 1] !== '/state?run=B&shown=B') bad.push('a late answer cancelled the choice of the user: ' + fetched[fetched.length - 1]);
  // The page names the run that it shows, so the server can keep it between two solo entries.
  answer = Object.assign({}, solo, {run: 'solo: q', question: 'Your OK is needed in the chat.', runs: [{name: 'solo: q', finished: false}]});
  next();
  await tick();
  next();
  await tick();
  if (fetched[fetched.length - 1] !== '/state?run=&shown=solo%3A%20q') bad.push('the page does not name the run it shows: ' + fetched[fetched.length - 1]);
  if (nodes.ask.hidden || document.title !== '(waiting) solo: q') bad.push('the question is not shown before the end: ' + document.title);
  // The work ended and no run is left: the page keeps its picture and says so.
  answer = {empty: true, error: 'There is no team run or solo work in this project.', runs: []};
  next();
  await tick();
  said('the work ended: the link', nodes.link.textContent, 'The work has ended');
  if (nodes.goal.textContent !== 'g') bad.push('the work ended: the last picture is gone: ' + nodes.goal.textContent);
  if (!nodes.ask.hidden || document.title.includes('waiting')) bad.push('the work ended: the question is still shown: ' + document.title);
  answer = Object.assign({}, solo, {run: 'solo: q', question: 'Your OK is needed in the chat.', runs: [{name: 'solo: q', finished: false}]});
  next();
  await tick();
  if (nodes.ask.hidden || nodes.link.textContent !== 'Live') bad.push('new work after the end does not take the page again');
  console.log(bad.length ? 'FAIL ' + bad.join('; ') : 'ok');
})();
JS
  out=$(node "$tmp/page.js" "$HERE/../assets/dashboard.html" 2>&1 || true)
  eq "the page script shows the question bar, waits on an unreadable board, shows solo work as text, keeps a choice during a poll, and says when the work ended" "$out" "ok"
else
  echo "SKIP page script: node is missing"
fi

echo "dashboard-smoke: $pass passed"
