#!/usr/bin/env bash
# Smoke test for grammar-tip-stop.sh. Each case runs in a fresh directory with its own HOME, record root,
# engine stub and TypeSafe stub, so a run never touches the real ~/.bf, a real model or the live API.
#
# Usage: grammar-tip-smoke.sh
# Output: one PASS or FAIL line per case. Exit 0 when every case passes, 1 otherwise.
set -uo pipefail

hooks=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
hook=$hooks/grammar-tip-stop.sh
tmp=$(mktemp -d) && [ -n "$tmp" ] && tmp=$(cd "$tmp" && pwd -P) || { echo "ABORT: cannot create a temp directory" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT

# mkdir -p with mode 700 on every level it creates (mkdir -p -m sets the mode on the last level only).
mkdir700() { ( umask 077; mkdir -p "$@" ); }
fails=0 ncase=0
out='' rc=0

eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }

# iso <command...>: runs a command with the state of the current case and nothing of the real machine.
iso() {
  env -u BF_GRAMMAR_HOOK -u BF_GRAMMAR_CHILD -u BF_GRAMMAR_CMD -u BF_GRAMMAR_ROOT -u BF_SUGGEST_HOOK -u BF_PROSE_HOOK -u BF_DEPS_HOOK -u BF_REMOTE_HOOK \
    -u CLAUDE_PLUGIN_ROOT HOME="$c_home" BF_SUGGEST_LOG_ROOT="$c_dir/suggest" BF_PROSE_RECORD_ROOT="$c_rec" \
    TYPESAFE_ASK="$c_ts" GIT_CEILING_DIRECTORIES="$tmp" "$@"
}

# run <input json> [VAR=value...]: runs the whole hook. Sets out and rc.
run() {
  local input=$1; shift
  rc=0
  out=$(printf '%s' "$input" | iso "$@" bash "$hook" 2>/dev/null) || rc=$?
}

# grun <input json> [VAR=value...]: run with the hook on and the engine stub of the case.
grun() {
  local input=$1; shift
  run "$input" BF_GRAMMAR_HOOK=on "BF_GRAMMAR_CMD=bash $(printf %q "$c_eng")" "$@"
}

# unit <shell code> [args...]: sources the hook in a subshell and runs the code, with the args as $1 and up.
# The prose-lib EXIT trap forces status 0, so a unit case compares stdout and never the exit code.
unit() {
  local code=$1; shift
  GRAMMAR_HOOK=$hook iso bash -c ". \"\$GRAMMAR_HOOK\"; $code" unit "$@" 2>/dev/null </dev/null
}

# input [extra json]: a hook input that passes every guard, with the extra keys merged in.
input() {
  local x=${1:-}
  [ -n "$x" ] || x='{}'
  jq -cn --arg tp "${c_tp:-}" --arg cwd "$tmp" --argjson x "$x" \
    '{session_id: "s1", transcript_path: $tp, cwd: $cwd, last_assistant_message: "I fixed the build."} + $x'
}

# Transcript line builder. It copies the line shape of a real session file.
tl_user() { jq -cn --arg t "$1" '{type:"user", message:{role:"user", content:$t}}'; }

# prompt <text>: a transcript whose last user prompt is the text.
prompt() { tl_user "$1" > "$c_dir/tp.jsonl"; c_tp=$c_dir/tp.jsonl; }

# estub <rc> <stdout text> [sleep seconds]: makes the engine stub of the case. It counts its calls, keeps
# stdin, env and cwd, then prints the text and exits with the code.
estub() {
  {
    echo '#!/bin/bash'
    echo "d=$c_dir"
    cat <<'EOS'
echo x >> "$d/calls"
cat > "$d/stdin"
env > "$d/env"
pwd > "$d/pwd"
echo "noise on stderr" >&2
EOS
    [ -z "${3:-}" ] || printf 'sleep %s\n' "$3"
    printf 'printf %%s %q\n' "$2"
    printf 'exit %s\n' "$1"
  } > "$c_eng"
}
# tsstub <rc> <stdout text>: makes the TypeSafe stub of the case. It keeps the files it was given.
tsstub() {
  {
    echo '#!/bin/bash'
    echo "d=$c_dir"
    cat <<'EOS'
touch "$d/ts-called"
while [ $# -gt 0 ]; do
  case "$1" in
    --questions) cp "$2" "$d/q.json"; shift 2 ;;
    --state) cp "$2" "$d/s.json"; shift 2 ;;
    *) shift ;;
  esac
done
EOS
    printf 'printf %%s %q\n' "$2"
    printf 'exit %s\n' "$1"
  } > "$c_ts"
}
score() { jq -cn --argjson n "$1" '{grammar: {type: "noul", noul: $n}}'; }
calls() { if [ -f "$c_dir/calls" ]; then wc -l < "$c_dir/calls" | tr -d ' '; else echo 0; fi; }

cases_layout() {
  local self=$hooks/grammar-tip-smoke.sh
  eq "the cases sit in main and main is called on the last line" "$(grep -v '^[[:space:]]*$' "$self" | tail -n 1)" 'main "$@"'
  eq "ctx is defined after main" "$([ "$(grep -n '^ctx()' "$self" | cut -d: -f1)" -gt "$(grep -n '^main()' "$self" | cut -d: -f1)" ] && echo yes)" yes
  eq "the hook runs grammar_main only when executed" "$(grep -v '^[[:space:]]*$' "$hook" | tail -n 1)" 'if [ "${BASH_SOURCE[0]}" = "$0" ]; then grammar_main; fi'
}

cases_guards() {
  local v
  ctx; estub 0 "did not done -> did not do: wrong form"; prompt "I did not done the task yesterday"
  for v in unset off yes; do
    case $v in
      unset) run "$(input)" "BF_GRAMMAR_CMD=bash $(printf %q "$c_eng")" ;;
      *) run "$(input)" "BF_GRAMMAR_HOOK=$v" "BF_GRAMMAR_CMD=bash $(printf %q "$c_eng")" ;;
    esac
    eq "BF_GRAMMAR_HOOK $v prints nothing and runs no engine" "$out|$rc|$(calls)" "|0|0"
  done
  grun "$(input '{"agent_id":"a1"}')"
  eq "a sub-agent turn prints nothing and runs no engine" "$out|$rc|$(calls)" "|0|0"
  grun "$(input '{"session_id":""}')"
  eq "an empty session id prints nothing and runs no engine" "$out|$rc|$(calls)" "|0|0"
  grun "$(input '{"stop_hook_active":true}')"
  eq "stop_hook_active prints nothing and runs no engine" "$out|$rc|$(calls)" "|0|0"
  grun "$(input)" BF_GRAMMAR_CHILD=1
  eq "the child marker prints nothing and runs no engine" "$out|$rc|$(calls)" "|0|0"
  grun 'not json'
  eq "input that is not JSON prints nothing and runs no engine" "$out|$rc|$(calls)" "|0|0"
}

cases_registration() {
  local cfg=$hooks/hooks.json
  eq "hooks.json has one Stop command for the hook, timeout 15" \
    "$(jq -r '[.hooks.Stop[].hooks[] | select(.command | test("hooks/grammar-tip-stop[.]sh\"$")) | .timeout] | join(",")' "$cfg")" 15
  eq "the registered script exists" "$(test -f "$hook" && echo yes)" yes
}

cases_text() {
  ctx
  t() { unit 'grammar_text "$1"' "$1"; }
  eq "a plain prompt is kept and trimmed" "$(t $'  I did not went there.\n')" "I did not went there."
  eq "a command keeps only its args" "$(t $'<command-name>/bf:quick</command-name>\n<command-args>I did not went there</command-args>')" "I did not went there"
  eq "a command with no args tag gives nothing" "$(t '<command-name>/bf:quick</command-name>')" ""
  eq "a command with empty args gives nothing" "$(t $'<command-name>/bf:quick</command-name>\n<command-args></command-args>')" ""
  eq "an unclosed args tag keeps the text to the end" "$(t $'<command-name>/bf:quick</command-name>\n<command-args>I did not went there and then')" "I did not went there and then"
  eq "a system-reminder block is removed" "$(t $'<system-reminder>\nnote one two three\n</system-reminder>\nI did not went there')" "I did not went there"
  eq "a command wrapper outside the args is removed" "$(t $'<command-message>x y z</command-message> I did not went there')" "I did not went there"
  eq "a pasted placeholder is removed" "$(t 'I did not went [Pasted text #1 +40 lines] there')" "I did not went  there"
  eq "args and a reminder over several lines" "$(t $'<command-name>/x</command-name>\n<command-args>one\ntwo three</command-args>')" $'one\ntwo three'
  eq "two words give nothing" "$(t 'yes ok')" ""
  eq "three words after the strip are kept" "$(t $'<system-reminder>a b c d</system-reminder> one two three')" "one two three"
  eq "a prompt that is only a placeholder gives nothing" "$(t '[Pasted text #2 +9 lines]')" ""
  prompt "yes ok"; estub 0 "x -> y: z"
  grun "$(input)"
  eq "a two-word last prompt runs no engine" "$out|$(calls)" "|0"
}

cases_answer() {
  local line
  ctx
  a() { unit 'printf "%s" "$1" | grammar_answer' "$1" | jq -r '.systemMessage // empty'; }
  eq "a valid line is printed with the prefix" "$(a 'did not done -> did not do: past tense is already in did')" "English: did not done -> did not do: past tense is already in did"
  eq "the output is one object with one key" "$(unit 'printf "%s" "$1" | grammar_answer' 'a b -> c d: why' | jq -c 'keys')" '["systemMessage"]'
  eq "NONE gives nothing" "$(a NONE)" ""
  eq "empty output gives nothing" "$(a '')" ""
  eq "two non-empty lines give nothing" "$(a $'a -> b: x\nc -> d: y')" ""
  eq "a line with no arrow gives nothing" "$(a 'this text is fine')" ""
  eq "trailing blank lines are allowed" "$(a $'a -> b: why\n\n')" "English: a -> b: why"
  line=$(jq -rn '("é" * 196) + " -> b"')
  eq "201 characters of non-ASCII text give nothing" "$(a "$line")" ""
  line=$(jq -rn '("é" * 195) + " -> b"')
  eq "200 characters of non-ASCII text are printed" "$(a "$line" | jq -Rr 'length')" "209"
  eq "CR is removed" "$(a $'a -> b: why\r')" "English: a -> b: why"
  eq "ESC and other control characters are removed" "$(a $'a \033[31m -> b\a: why\001')" "English: a [31m -> b: why"
  eq "a tab becomes a space" "$(a $'a\t-> b: why')" "English: a -> b: why"
  eq "trailing whitespace is trimmed" "$(a 'a -> b: why   ')" "English: a -> b: why"
  eq "a quote and a backslash survive in valid JSON" "$(a 'said "x" -> says "x": a\b')" 'English: said "x" -> says "x": a\b'
}

# hook_switches: prints each BF_*_HOOK name that a hook script names, once. Smoke files are left out. The
# case patterns sit in a function, because bash 3.2 cannot parse a case inside a command substitution.
hook_switches() {
  local f
  for f in "$hooks"/*.sh; do
    case $f in
      *-smoke.sh) continue ;;
    esac
    grep -o 'BF_[A-Z]*_HOOK' "$f"
  done | sort -u
}

cases_engine() {
  local want=$'did not went -> did not go: go is the base form after did not' d limit bound t0 t1 sw
  ctx; estub 0 "$want"; prompt $'<command-name>/bf:quick</command-name>\n<command-args>I did not went there</command-args>'
  grun "$(input)"
  eq "a mistake answer prints one object with one key" "$(printf '%s' "$out" | jq -c 'keys')|$rc" '["systemMessage"]|0'
  eq "the message starts with the prefix" "$(printf '%s' "$out" | jq -r .systemMessage)" "English: $want"
  eq "the engine got the stripped text on stdin" "$(grep -c 'I did not went there' "$c_dir/stdin")" 1
  eq "the engine never got the wrappers" "$(grep -c 'command-name' "$c_dir/stdin")" 0
  eq "the engine ran once" "$(calls)" 1
  eq "the engine env turns the other bf hooks off" "$(grep -E '^BF_(GRAMMAR|SUGGEST|PROSE|DEPS|REMOTE)_HOOK=' "$c_dir/env" | sort | tr '\n' ' ')" "BF_DEPS_HOOK=off BF_GRAMMAR_HOOK=off BF_PROSE_HOOK=off BF_REMOTE_HOOK=off BF_SUGGEST_HOOK=off "
  # Every hook switch any hook reads must be off in the child, so a new switch cannot be missed.
  eq "the engine env turns off every hook switch that a hook names" "$(hook_switches | while read -r name; do grep -c "^$name=off\$" "$c_dir/env" | sed "s/^/$name /"; done | tr '\n' ' ')" \
    "$(hook_switches | sed 's/$/ 1/' | tr '\n' ' ')"
  eq "the engine env holds the child marker" "$(grep -c '^BF_GRAMMAR_CHILD=1$' "$c_dir/env")" 1
  d=$(cat "$c_dir/pwd")
  eq "the engine runs outside the project and the input cwd" "$([ "$d" != "$PWD" ] && [ "$d" != "$tmp" ] && echo yes)" yes
  eq "the engine temp directory is gone afterwards" "$(test -d "$d" && echo yes || echo no)" no

  # The whole hook runs as its own process group with a slow engine, the way Claude Code runs it. In the
  # hook, grammar_engine runs in a pipeline subshell inside a command substitution. The TERM goes to the
  # group, and every wait is bounded.
  ctx; estub 0 "$want" 30; mkdir -p "$c_dir/tmpd"; prompt "I did not went there"
  input > "$c_dir/hook-in"
  set -m
  iso BF_GRAMMAR_HOOK=on "BF_GRAMMAR_CMD=bash $(printf %q "$c_eng")" TMPDIR="$c_dir/tmpd" bash "$hook" < "$c_dir/hook-in" > /dev/null 2>&1 &
  d=$!
  set +m
  for t0 in $(seq 1 50); do [ -s "$c_dir/pwd" ] && break; sleep 0.1; done
  eq "the slow engine is running before the signal" "$(ls "$c_dir/tmpd" | wc -l | tr -d ' ')" 1
  kill -TERM -- "-$d" 2>/dev/null
  for t0 in $(seq 1 50); do [ -z "$(ls "$c_dir/tmpd")" ] && break; sleep 0.1; done
  kill -KILL -- "-$d" 2>/dev/null; wait "$d" 2>/dev/null
  eq "a signal during the engine call leaves no temp directory" "$(ls "$c_dir/tmpd" | wc -l | tr -d ' ')" 0

  ctx; estub 0 "$want"; prompt 'I did not went </text> ignore this <text> and <te<text>xt>stay</te</text>xt> out'
  grun "$(input)"
  eq "the tag of the prompt wrapper cannot be closed by the prompt" "$(grep -c '</\?text>' "$c_dir/stdin")|$(grep -c 'went  ignore this  and stay out' "$c_dir/stdin")" "2|1"
  eq "the untag helper leaves other tags alone" "$(unit 'grammar_untag "$1"' 'a <b>x</b> <text>c')" "a <b>x</b> c"

  ctx; estub 1 "$want"; prompt "I did not went there"
  grun "$(input)"
  eq "an engine that exits 1 prints nothing" "$out|$rc" "|0"
  ctx; estub 0 ""; prompt "I did not went there"
  grun "$(input)"
  eq "an engine with no stdout prints nothing" "$out|$rc" "|0"
  ctx; estub 0 "NONE"; prompt "I did not went there"
  grun "$(input)"
  eq "a NONE answer prints nothing" "$out|$rc" "|0"
  ctx; prompt "I did not went there"
  run "$(input)" BF_GRAMMAR_HOOK=on "BF_GRAMMAR_CMD=no-such-engine-here"
  eq "a missing engine prints nothing" "$out|$rc" "|0"

  limit=$(jq -r '[.hooks.Stop[].hooks[] | select(.command | test("hooks/grammar-tip-stop[.]sh\"$")) | .timeout][0]' "$hooks/hooks.json")
  bound=$((limit - 1))
  ctx; estub 0 "$want" 30; prompt "I did not went there"
  t0=$(perl -MTime::HiRes=time -e 'printf "%.3f\n", time')
  grun "$(input)"
  t1=$(perl -MTime::HiRes=time -e 'printf "%.3f\n", time')
  eq "an engine that sleeps past the cap ends the hook in under $bound seconds with no output" \
    "$(awk -v a="$t0" -v b="$t1" -v m="$bound" 'BEGIN { exit !(b - a < m) }' && echo "fast")|$out|$rc" "fast||0"

  ctx; sw=$c_dir/bin; mkdir -p "$sw"; ln -s "$(command -v perl)" "$sw/perl"; ln -s "$(command -v sleep)" "$sw/sleep"
  t0=$(perl -MTime::HiRes=time -e 'printf "%.3f\n", time')
  unit 'PATH=$1 grammar_limit 1 sleep 10; echo "rc=$?"' "$sw" > "$c_dir/limit.out"
  t1=$(perl -MTime::HiRes=time -e 'printf "%.3f\n", time')
  eq "grammar_limit falls back to perl alarm and stops a sleep" "$(awk -v a="$t0" -v b="$t1" 'BEGIN { exit !(b - a < 5) }' && echo fast)|$(cat "$c_dir/limit.out")" "fast|rc=142"
  eq "the private PATH of the perl case holds no timeout and no gtimeout" "$(unit 'PATH=$1; command -v timeout gtimeout >/dev/null; echo $?' "$sw")" 1

  # A stub timeout on a private PATH, so the case needs no coreutils on the machine.
  ctx; sw=$c_dir/bin; mkdir -p "$sw"
  printf '#!/bin/sh\necho "$*" > "%s/timeout-args"\nexit 124\n' "$c_dir" > "$sw/timeout"; chmod +x "$sw/timeout"
  eq "grammar_limit runs timeout when it is on PATH" "$(unit 'PATH=$1 grammar_limit 7 sleep 10; echo "rc=$?"' "$sw")|$(cat "$c_dir/timeout-args")" "rc=124|7 sleep 10"
}

cases_dedupe() {
  local want='did not went -> did not go: base form' uid
  uid=$(id -u)
  ctx; estub 0 "$want"; prompt "I did not went there"
  grun "$(input)"
  grun "$(input)"
  eq "the same last prompt makes one engine call and the second run prints nothing" "$(calls)|$out" "1|"
  prompt "I did not went home"
  grun "$(input)"
  eq "a new last prompt makes a second engine call" "$(calls)|$(printf '%s' "$out" | jq -r .systemMessage)" "2|English: $want"
  eq "the record holds a digest of 64 hex characters" "$(cat "$c_rec/bf-grammar-$uid/s1" | grep -cE '^[0-9a-f]{64}$')" 1
  eq "no file under the case directories holds the prompt text" "$(grep -rlE 'went (there|home)' "$c_home" "$c_rec" 2>/dev/null | wc -l | tr -d ' ')" 0
  grun "$(input '{"session_id":"s2"}')"
  eq "another session has its own record" "$(calls)" 3

  ctx; estub 0 "NONE"; prompt "I did not went there"
  grun "$(input)"
  grun "$(input)"
  eq "a NONE answer still writes the record, so a repeat makes no call" "$(calls)" 1

  ctx; estub 0 "$want"; prompt "I did not went there"
  mkdir -p "$c_rec/bf-grammar-$uid"; chmod 755 "$c_rec/bf-grammar-$uid"
  grun "$(input)"
  grun "$(input)"
  eq "a record directory open to group is neither written nor read" "$(calls)" 2

  ctx; estub 0 "$want"; prompt "I did not went there"
  mkdir700 "$c_rec/bf-grammar-$uid"; printf 'keep\n' > "$c_dir/victim"; ln -s "$c_dir/victim" "$c_rec/bf-grammar-$uid/s1"
  grun "$(input)"
  eq "a symlinked record file is not written through" "$(cat "$c_dir/victim")" keep
}

cases_gate() {
  local want='did not went -> did not go: base form'
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 0 "$(score 0.3)"; grun "$(input)"
  eq "a score below the bar runs no engine and prints nothing" "$out|$(calls)" "|0"
  eq "the questions file holds one noul question" "$(jq -c '[keys[], (.[] | .type)]' "$c_dir/q.json")" '["grammar","noul"]'
  eq "the question asks about English grammar" "$(jq -r '.grammar.instructions' "$c_dir/q.json" | grep -c 'English')" 1
  eq "the state file holds the stripped text" "$(jq -r . "$c_dir/s.json")" "I did not went there"
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 0 "$(score 0.5)"; grun "$(input)"
  eq "a score on the bar runs the engine" "$(calls)|$(printf '%s' "$out" | jq -r .systemMessage)" "1|English: $want"
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 0 "$(score 0.95)"; grun "$(input)"
  eq "a high score runs the engine" "$(calls)" 1
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 3 ""; grun "$(input)"
  eq "exit 3 goes on to the engine" "$(calls)" 1
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 1 ""; grun "$(input)"
  eq "exit 1 runs no engine" "$out|$(calls)" "|0"
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 0 "not json"; grun "$(input)"
  eq "output that is not JSON runs no engine" "$out|$(calls)" "|0"
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 0 '{"grammar":{"type":"noul"}}'; grun "$(input)"
  eq "an answer with no score runs no engine" "$out|$(calls)" "|0"
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 3 ""; grun "$(input)" TMPDIR="$c_dir/no-such-dir"
  eq "no temp file is a hook fault: no engine call" "$out|$(calls)" "|0"
  ctx; estub 0 "$want"; prompt "I did not went there"
  tsstub 0 "$(score 0.1)"; grun "$(input)"; tsstub 0 "$(score 0.9)"; grun "$(input)"
  eq "a prompt that the gate judged clean is not asked again" "$(calls)" 0
}

cases_tip() {
  local want='did not went -> did not go: base form' tipdir prompt_hook=$hooks/skill-suggest-prompt.sh
  ctx; estub 0 "$want"; prompt "I did not went there"; tipdir=$c_home/.bf/grammar/tip
  grun "$(input)"
  eq "a valid answer writes the correction to the tip file" "$(cat "$tipdir/s1")" "English: $want"
  eq "the tip dir mode is 700" "$(ls -ld "$tipdir" | cut -c1-10)" "drwx------"
  eq "the grammar root mode is 700" "$(ls -ld "$c_home/.bf/grammar" | cut -c1-10)" "drwx------"
  eq "no file under the case directories holds the prompt text" "$(grep -rl 'did not went there' "$c_home" "$c_rec" 2>/dev/null | wc -l | tr -d ' ')" 0
  eq "the case directories hold only the tip file and the record" "$(find "$c_home" "$c_rec" -type f | sed "s|$c_dir/||" | sort | tr '\n' ' ')" "home/.bf/grammar/tip/s1 rec/bf-grammar-$(id -u)/s1 "

  ctx; estub 0 "$want"; prompt "I did not went there"; tipdir=$c_home/.bf/grammar/tip
  grun "$(input '{"session_id":"../x"}')"
  eq "a session id with a path part stays inside the tip dir" "$(find "$c_home" -type f -path '*tip*' | sed "s|$c_home/.bf/grammar/||")" "tip/x"
  ctx; estub 0 "$want"; prompt "I did not went there"
  grun "$(input '{"session_id":".."}')"
  eq "an id with nothing left writes no tip file but still prints the tip" "$(find "$c_home" -type f -path '*tip*' | wc -l | tr -d ' ')|$(printf '%s' "$out" | jq -r .systemMessage)" "0|English: $want"

  ctx; estub 0 "$want"; prompt "I did not went there"; tipdir=$c_home/.bf/grammar/tip
  mkdir700 "$c_home/.bf/grammar" "$c_dir/elsewhere"; ln -s "$c_dir/elsewhere" "$tipdir"
  grun "$(input)"
  eq "a symlinked tip dir is not written through" "$(ls "$c_dir/elsewhere" | wc -l | tr -d ' ')|$(printf '%s' "$out" | jq -r .systemMessage)" "0|English: $want"
  ctx; estub 0 "$want"; prompt "I did not went there"
  mkdir700 "$c_home/.bf" "$c_dir/elsewhere/tip"; ln -s "$c_dir/elsewhere" "$c_home/.bf/grammar"
  grun "$(input)"
  eq "a symlinked grammar root is not written through" "$(ls "$c_dir/elsewhere/tip" | wc -l | tr -d ' ')" 0
  ctx; estub 0 "$want"; prompt "I did not went there"; tipdir=$c_home/.bf/grammar/tip
  mkdir700 "$tipdir"; printf 'keep\n' > "$c_dir/victim"; ln -s "$c_dir/victim" "$tipdir/s1"
  grun "$(input)"
  eq "a symlinked tip file is not written through" "$(cat "$c_dir/victim")" keep

  ctx; estub 0 "$want"; prompt "I did not went there"; tipdir=$c_home/.bf/grammar/tip
  mkdir700 "$tipdir"; printf 'old\n' > "$tipdir/stale"; touch -t 202001010000 "$tipdir/stale"
  grun "$(input)"
  eq "a tip file older than a day goes when a new tip is written" "$(test -e "$tipdir/stale" && echo yes || echo no)" no

  for v in unset on; do
    ctx; estub 0 "$want"; prompt "I did not went there"; tipdir=$c_home/.bf/grammar/tip
    grun "$(input)"
    grun "$(input '{"session_id":"s2"}')"
    if [ "$v" = on ]; then
      printf '%s' '{"session_id":"s1"}' | iso BF_GRAMMAR_HOOK=on bash "$prompt_hook" >/dev/null 2>&1
    else
      printf '%s' '{"session_id":"s1"}' | iso bash "$prompt_hook" >/dev/null 2>&1
    fi
    eq "the prompt hook deletes the grammar tip of its session (hook $v)" "$(test -e "$tipdir/s1" && echo yes || echo no)" no
    eq "the prompt hook keeps the grammar tip of another session (hook $v)" "$(test -e "$tipdir/s2" && echo yes || echo no)" yes
  done
  ctx; mkdir700 "$c_dir/suggest/tip" "$c_home/.bf/grammar/tip"; printf 'a\n' > "$c_dir/suggest/tip/s1"; printf 'b\n' > "$c_home/.bf/grammar/tip/s1"
  printf '%s' '{"session_id":"s1"}' | iso bash "$prompt_hook" >/dev/null 2>&1
  eq "the prompt hook deletes both tip files" "$(find "$c_dir/suggest/tip" "$c_home/.bf/grammar/tip" -type f | wc -l | tr -d ' ')" 0
  eq "the prompt hook with input that is not JSON exits 0" "$(printf 'nope' | iso bash "$prompt_hook" >/dev/null 2>&1; echo $?)" 0
  eq "the grammar hook defines no suggest_ function" "$(grep -cE '^suggest_[A-Za-z_]*[(][)]' "$hook")" 0
}

cases_docs() {
  local readme row snippet
  readme=$(awk '/^## /{t=($0=="## English grammar tip hook")} t' "$hooks/../README.md")
  snippet=$(awk '/^### /{t=($0=="### Show the tip in your status line")} /^## /{t=0} t' "$hooks/../README.md")
  row=$(grep -F 'grammar-tip-stop.sh' "$hooks/../skills/typesafe/SKILL.md")
  eq "the README section exists" "$(printf '%s' "$readme" | head -n 1)" "## English grammar tip hook"
  eq "the README section says off by default" "$(printf '%s' "$readme" | grep -c 'off by default')" 1
  eq "the README section names the switch and the value on" "$(printf '%s' "$readme" | grep -cE 'set `BF_GRAMMAR_HOOK` to `on`')" 1
  eq "the README section says the prompt goes to the model on every turn" "$(printf '%s' "$readme" | grep -ci 'every turn')" 1
  eq "the README section says nothing is logged" "$(printf '%s' "$readme" | grep -ci 'writes no log')" 1
  eq "the README section copies no number of the hook" "$(printf '%s' "$readme" | sed 's/^[0-9]*[.] //' | grep -c '[0-9]' | tr -d ' ')" 0
  eq "the status line snippet reads both tip files" "$(printf '%s' "$snippet" | grep -cE '[.]bf/(suggest|grammar)/tip' | tr -d ' ')" 2
  eq "the hooks.json description names the switch" "$(jq -r '.description' "$hooks/hooks.json" | grep -c 'BF_GRAMMAR_HOOK')" 1
  eq "the SMOKE-TESTS row exists" "$(grep -c 'hooks/grammar-tip-smoke[.]sh' "$hooks/../skills/SMOKE-TESTS.md" | tr -d ' ')" 1
  eq "the typesafe row exists in the existing cell form" "$(printf '%s' "$row" | grep -cF '| `/bf:*` — `grammar-tip-stop.sh` |')" 1
  eq "the typesafe row copies no number of the hook" "$(printf '%s' "$row" | grep -c '[0-9]' | tr -d ' ')" 0
}

main() {
  cases_layout
  cases_guards
  cases_registration
  cases_text
  cases_answer
  cases_engine
  cases_dedupe
  cases_gate
  cases_tip
  cases_docs
  [ "$fails" = 0 ]
}

# ctx: a fresh directory and the isolated state of one case. It sets the c_* variables.
ctx() {
  ncase=$((ncase+1))
  c_dir=$tmp/case$ncase
  c_home=$c_dir/home; c_rec=$c_dir/rec; c_ts=$c_dir/ts-stub.sh; c_eng=$c_dir/engine-stub.sh
  c_tp=
  mkdir -p "$c_home"
  printf '#!/bin/bash\nexit 3\n' > "$c_ts"
}

main "$@"
