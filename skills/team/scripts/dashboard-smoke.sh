#!/usr/bin/env bash
# Smoke cases for dashboard.py, and for the board.sh and hook paths that start or feed it.
# Everything runs in a temp folder with its own HOME, on ports that the system picks. It starts no
# browser, because stubs named open and xdg-open come first on PATH.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
tmp=$(mktemp -d)
pids=""
cleanup() {
  for p in $pids; do kill "$p" 2>/dev/null || true; done
  rm -rf "$tmp"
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
  PATH="$tmp/bin:$PATH" python3 -B "$HERE/dashboard.py" serve "$1" 0 > "$out_file" 2>&1 &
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
[ "$status_calls" -le 1 ] || fail "five polls made $status_calls status calls"
pass=$((pass + 1))
grep -q -- '--no-optional-locks' "$tmp/gitcalls" || fail "git ran with optional locks"
pass=$((pass + 1))

echo "dashboard-smoke: $pass passed"
