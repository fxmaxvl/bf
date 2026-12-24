#!/usr/bin/env bash
# Smoke check for codex-research.sh with a fake codex on PATH. No network calls.
#
# Usage: codex-research-smoke.sh
# Output: one PASS/FAIL line per case. Exits non-zero on any failure.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$here/codex-research.sh
command -v jq >/dev/null || { echo "FAIL jq is required"; exit 1; }
tmp=$(mktemp -d) || { echo "ABORT: cannot create a temp directory" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT
fails=0
eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }

mkdir "$tmp/bin" "$tmp/my data"
cat > "$tmp/bin/codex" <<'FAKE'
#!/usr/bin/env bash
if [ "$1" = login ]; then [ "${FAKE_MODE:-}" != logged_out ]; exit $?; fi
printf '%s\n' "$@" > "$FAKE_ARGS"
cat > "$FAKE_ARGS.stdin"
while [ $# -gt 0 ]; do
  case "$1" in -o) last=$2; shift ;; -C) ls -A "$2" | wc -l | tr -d ' ' > "$FAKE_ARGS.files"; shift ;; esac
  shift
done
fail_turn() { jq -nc --arg m "$1" '{type:"turn.failed",error:{message:$m}}'; exit 1; }
case "${FAKE_MODE:-ok}" in
  model) fail_turn '{"error":{"message":"The model is not supported","code":"model_not_found"}}' ;;
  limit) fail_turn 'You have hit your usage limit' ;;
  auth) fail_turn 'unexpected status 401 Unauthorized' ;;
  decoy) echo '{"type":"item.completed","item":{"type":"web_search","text":"model_not_found usage limit"}}'; fail_turn 'stream closed' ;;
  junk) echo 'not json' > "$last" ;;
  shape) echo '{"answer":"x","findings":"none","not_found":[]}' > "$last" ;;
  silent) ;;
  slow) echo $$ > "$FAKE_ARGS.pid"; exec sleep 60 ;;
  *) echo '{"sub_question":"q","answer":"a","findings":[{"claim":"c","url_or_path":"https://x"}],"not_found":[]}' > "$last" ;;
esac
echo '{"type":"turn.completed","usage":{"input_tokens":100,"cached_input_tokens":70,"output_tokens":20}}'
FAKE
chmod +x "$tmp/bin/codex"
export PATH="$tmp/bin:$PATH" FAKE_ARGS="$tmp/args"
unset BF_CODEX_RESEARCH_MODEL BF_CODEX_RESOLVER_MODEL BF_CODEX_RESEARCH_EFFORT

printf '%s\n' "It's \$HOME, a \"quote\" & #1" > "$tmp/prompt.txt"
out="$tmp/my data/round-1-a.json"
# run <mode> [role]: sets res, code and rc.
run() { rm -f "$out"; res=$(FAKE_MODE=$1 bash "$script" "$tmp/prompt.txt" "$out" ${2:+"$2"}); rc=$?; code=$(jq -r '.code // .status' <<< "$res"); }
after() { awk -v f="$1" 'p { print; exit } $0 == f { p = 1 }' "$tmp/args"; }

run ok
eq "success" "$code $rc $(jq -r '"\(.findings) \(.new_tokens) \(.cached_tokens) \(.model)"' <<< "$res")" "ok 0 1 50 70 gpt-6.2-sol"
eq "findings are written to a path with a space" "$(jq -r .answer "$out")" a
eq "the prompt reaches codex unchanged" "$(cat "$tmp/args.stdin")" "$(cat "$tmp/prompt.txt")"
eq "read-only sandbox" "$(after -s)" read-only
eq "live web search" "$(after --web-search)" live
eq "effort" "$(after --effort)" medium
eq "the working directory is empty" "$(cat "$tmp/args.files")" 0
eq "user config, session files and git check are off" \
  "$(grep -cxE -e '--ignore-user-config|--ephemeral|--skip-git-repo-check' "$tmp/args")" 3
eq "the schema is valid JSON" "$(jq -r .type "$(after --output-schema)")" object
run ok resolver
eq "resolver model" "$(after -m)" gpt-6.3-astra
BF_CODEX_RESEARCH_MODEL=other run ok
eq "model override" "$(after -m)" other

for c in "model model_rejected 3" "limit usage_limit 4" "auth logged_out 5" "decoy failed 1" \
         "junk invalid_output 1" "shape invalid_output 1" "silent invalid_output 1"; do
  set -- $c
  run "$1"
  eq "$1 gives $2" "$code $rc" "$2 $3"
  eq "$1 writes no findings" "$([ -e "$out" ] && echo yes || echo no)" no
done

rm -f "$out"
FAKE_MODE=slow bash "$script" "$tmp/prompt.txt" "$out" >/dev/null & runner=$!
for _ in $(seq 50); do [ -s "$tmp/args.pid" ] && break; sleep 0.1; done
kill -TERM "$runner"; wait "$runner" 2>/dev/null
eq "a stopped run exits 143" "$?" 143
eq "a stopped run stops codex" "$(kill -0 "$(cat "$tmp/args.pid")" 2>/dev/null && echo alive || echo stopped)" stopped

run ok nobody
eq "unknown role" "$code $rc" "usage 2"
rm -f "$tmp/args"
echo "Read /Users/someone/work/app.ts" > "$tmp/prompt.txt"
run ok
eq "a home path in the prompt is refused" "$code $rc" "private_path 2"
eq "codex never starts on a refused prompt" "$([ -e "$tmp/args" ] && echo yes || echo no)" no
: > "$tmp/prompt.txt"
run ok
eq "empty prompt" "$code $rc" "usage 2"

eq "check passes" "$(bash "$script" --check | jq -r .status)" ok
eq "check finds a missing login" "$(FAKE_MODE=logged_out bash "$script" --check | jq -r .code)" logged_out
mkdir "$tmp/nocodex"; ln -s "$(command -v jq)" "$tmp/nocodex/jq"
eq "check finds a missing codex" "$(PATH="$tmp/nocodex:/usr/bin:/bin" /bin/bash "$script" --check | jq -r .code)" no_codex
[ "$fails" -eq 0 ]
