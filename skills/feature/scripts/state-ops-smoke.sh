#!/usr/bin/env bash
# Smoke test for state-ops.sh's config flag resolution against a throwaway HOME and repo.
#
# Usage: state-ops-smoke.sh
# Output: one PASS/FAIL line per case; exit 0 when every case passes, 1 otherwise.
set -euo pipefail

script=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/state-ops.sh
tmp=$(mktemp -d) && [ -n "$tmp" ] && tmp=$(cd "$tmp" && pwd -P) || { echo "ABORT: cannot create a temp directory" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT

fails=0
eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }

key=parallel_audit
flag() { python3 -c 'import json,sys; print(json.load(sys.stdin)[sys.argv[1]])' "$key"; }

# $1 case name, $2 config.json contents ("-" for no file)
resolve() {
    local home=$tmp/$1/home repo=$tmp/$1/repo
    mkdir -p "$home/.bf" "$repo"
    git -C "$repo" init -q
    [ "$2" = "-" ] || printf '%s\n' "$2" > "$home/.bf/config.json"
    (cd "$repo" && HOME=$home bash "$script" --read-config 2>"$tmp/$1/err" | flag)
    (cd "$repo" && HOME=$home bash "$script" --init --slug t --idea x --mode quick 2>>"$tmp/$1/err" | flag)
}
warned() { grep -c 'Warning: could not read' "$tmp/$1/err" || true; }

eq "no config -> default on (read-config, init)" "$(resolve none - | tr '\n' ' ')" "True True "
eq "key absent -> default on" "$(resolve empty '{}' | tr '\n' ' ')" "True True "
eq "explicit false opts out" "$(resolve off '{"parallel_audit": false}' | tr '\n' ' ')" "False False "
eq "malformed config -> default on" "$(resolve bad '{oops' | tr '\n' ' ')" "True True "
eq "malformed config warns on each read" "$(warned bad)" 2
eq "readable config warns nothing" "$(warned none)$(warned empty)$(warned off)" "000"

key=auto_fix_style
eq "auto_fix_style: no config -> default off" "$(resolve afs-none - | tr '\n' ' ')" "False False "
eq "auto_fix_style: explicit true opts in" "$(resolve afs-on '{"auto_fix_style": true}' | tr '\n' ' ')" "True True "
eq "auto_fix_style: malformed config -> default off" "$(resolve afs-bad '{oops' | tr '\n' ' ')" "False False "
eq "auto_fix_style: read mode returns the init-time snapshot" "$(cd "$tmp/afs-on/repo" && HOME=$tmp/afs-none/home bash "$script" | flag)" True

key=skip_plan_gates
eq "skip_plan_gates: no config -> default off" "$(resolve spg-none - | tr '\n' ' ')" "False False "
eq "skip_plan_gates: explicit true opts in" "$(resolve spg-on '{"skip_plan_gates": true}' | tr '\n' ' ')" "True True "
eq "skip_plan_gates: malformed config -> default off" "$(resolve spg-bad '{oops' | tr '\n' ' ')" "False False "
eq "skip_plan_gates: read mode returns the init-time snapshot" "$(cd "$tmp/spg-on/repo" && HOME=$tmp/spg-none/home bash "$script" | flag)" True
eq "skip_plan_gates: string \"false\" -> false" "$(resolve spg-str '{"skip_plan_gates": "false"}' | tr '\n' ' ')" "False False "
eq "skip_plan_gates: 1 -> default off" "$(resolve spg-int '{"skip_plan_gates": 1}' | tr '\n' ' ')" "False False "
key=auto_fix_style
eq "auto_fix_style: string \"true\" -> default off" "$(resolve afs-str '{"auto_fix_style": "true"}' | tr '\n' ' ')" "False False "
key=parallel_audit
eq "parallel_audit: string \"false\" -> default on" "$(resolve pa-str '{"parallel_audit": "false"}' | tr '\n' ' ')" "True True "


repo=$tmp/baseline/repo home=$tmp/baseline/home
mkdir -p "$repo" "$home"
git -C "$repo" init -q
mkdir -p "$repo/.bf/x" && echo s > "$repo/stray one.md" && echo b > "$repo/.bf/x/b.md"
baseline=$(cd "$repo" && HOME=$home bash "$script" --init --slug t --idea x 2>/dev/null |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["paths"]["untracked_baseline"])')
eq "init writes the untracked baseline, .bf/ excluded" "$(tr '\0' '\n' < "$baseline")" "stray one.md"

pending() { (cd "$repo" && bash "$script" | python3 -c 'import json,sys; print(json.load(sys.stdin)["pending_fixes"])'); }
(cd "$repo" && bash "$script" pending_fixes=C1,K2 >/dev/null)
eq "pending_fixes round-trips through read" "$(pending)" "C1,K2"
(cd "$repo" && bash "$script" pending_fixes=null >/dev/null)
eq "pending_fixes=null clears it" "$(pending)" None
(cd "$repo" && bash "$script" fix_base=abc123 >/dev/null)
eq "fix_base round-trips through read" "$( (cd "$repo" && bash "$script") | python3 -c 'import json,sys; print(json.load(sys.stdin)["fix_base"])')" abc123
(cd "$repo" && bash "$script" fixing=K2 >/dev/null)
eq "fixing round-trips through read" "$( (cd "$repo" && bash "$script") | python3 -c 'import json,sys; print(json.load(sys.stdin)["fixing"])')" K2
(cd "$repo" && bash "$script" fixing=null >/dev/null)
eq "fixing=null clears it" "$( (cd "$repo" && bash "$script") | python3 -c 'import json,sys; print(json.load(sys.stdin)["fixing"])')" None

archive() { (cd "$repo" && bash "$script" --archive); }
temp=$(cd "$repo" && bash "$script" | python3 -c 'import json,sys; print(json.load(sys.stdin)["paths"]["temp"])')
echo old > "$temp"
first=$(archive)
eq "archive moves the run's temp file with the state" "$(cat "${first%build-state.json}temp.md")" old
(cd "$repo" && HOME=$home bash "$script" --init --slug t --idea y >/dev/null)
eq "same-hour rerun starts without the old temp file" "$([ -e "$temp" ] && echo kept || echo gone)" gone
second=$(archive)
eq "second same-hour archive gets its own name" "$([ "$first" != "$second" ] && echo distinct || echo "reused $first")" distinct
idea() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["idea"])' "$1"; }
eq "both archived states survive" "$(idea "$first")$(idea "$second")" xy

echo '{bad' > "$repo/.bf/sessions/build-state.json"
eq "read of a corrupt state returns an error object" "$( (cd "$repo" && bash "$script" 2>&1 >/dev/null) |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["corrupt"])')" True
corrupt=$(archive)
eq "archive moves a corrupt state aside" "${corrupt##*/}:$(cat "$corrupt"):$([ -e "$repo/.bf/sessions/build-state.json" ] && echo left || echo moved)" "corrupt-build-state.json:{bad:moved"
for s in '{}' '{"mode":"quick"}'; do
    echo "$s" > "$repo/.bf/sessions/build-state.json"
    eq "read of $s (missing keys) returns a corrupt error object" "$( (cd "$repo" && bash "$script" 2>&1 >/dev/null) |
        python3 -c 'import json,sys; print(json.load(sys.stdin)["corrupt"])')" True
    moved=$(archive)
    eq "archive moves $s aside" "$(cat "$moved"):$([ -e "$repo/.bf/sessions/build-state.json" ] && echo left || echo moved)" "$s:moved"
done
rc=0; gone=$(cd "$repo" && bash "$script" --archive 2>"$tmp/archive-err") || rc=$?
eq "archive with no state exits 0 and prints no path" "$rc:$gone" "0:"
eq "archive with no state says so on stderr" "$(grep -c 'nothing to archive' "$tmp/archive-err")" 1

co=$tmp/commit-only
mkdir -p "$co" && git -C "$co" init -q
co_read() { (cd "$co" && HOME=$tmp/commit-only bash "$script" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("commit_only", "missing"))'); }
(cd "$co" && HOME=$tmp/commit-only bash "$script" --init --slug t --idea x --mode quick >/dev/null 2>&1)
eq "commit_only: init reads back as null" "$(co_read)" None
(cd "$co" && HOME=$tmp/commit-only bash "$script" commit_only=true >/dev/null)
eq "commit_only: a saved answer survives a read" "$(co_read)" True
team_read() { (cd "$co" && HOME=$tmp/commit-only bash "$script" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("team", "missing"))'); }
eq "team: unset reads back as false" "$(team_read)" False
(cd "$co" && HOME=$tmp/commit-only bash "$script" team=true >/dev/null)
eq "team: a saved flag survives a read" "$(team_read)" True
rb_read() { (cd "$co" && HOME=$tmp/commit-only bash "$script" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("rework_base", "missing"))'); }
eq "rework_base: unset reads back as null" "$(rb_read)" None
(cd "$co" && HOME=$tmp/commit-only bash "$script" rework_base=abc1234 >/dev/null)
eq "rework_base: a saved sha survives a read" "$(rb_read)" abc1234
(cd "$co" && HOME=$tmp/commit-only bash "$script" phase=review-impl >/dev/null)
eq "rework_base: a saved sha survives a later phase write" "$(rb_read)" abc1234

[ "$fails" -eq 0 ]
