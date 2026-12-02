#!/usr/bin/env bash
# Smoke test for init-probe.sh's state_matches against a throwaway repo with a fixture state.
#
# Usage: init-probe-smoke.sh
# Output: one PASS/FAIL line per case; exit 0 when every case passes, 1 otherwise.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d) && [ -n "$tmp" ] && tmp=$(cd "$tmp" && pwd -P) || { echo "ABORT: cannot create a temp directory" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT

fails=0
eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }

repo=$tmp/repo
mkdir -p "$repo" "$tmp/home"
git -C "$repo" init -q
probe() { (cd "$repo" && printf '%s' "$1" | bash "$dir/init-probe.sh" | python3 -c 'import json,sys; print(json.load(sys.stdin)["state_matches"])'); }

eq "no state -> null" "$(probe 'add dark mode')" None
(cd "$repo" && HOME=$tmp/home bash "$dir/state-ops.sh" --init --slug dark-mode --idea 'add dark mode' --mode quick >/dev/null)
eq "empty args resume" "$(probe '')" True
eq "same idea and mode resume" "$(probe '--quick add dark mode')" True
eq "foreign idea" "$(probe '--quick fix login bug')" False
eq "same idea, other mode" "$(probe 'add dark mode')" False
eq "gh issue not in state" "$(probe '--quick GH-ISSUE:7 add dark mode')" False
(cd "$repo" && bash "$dir/state-ops.sh" mode=review >/dev/null)
eq "review leftover, empty args" "$(probe '')" False

archived=$(cd "$repo" && bash "$dir/state-ops.sh" --archive)
case ${archived#"$repo"/} in .bf/sessions/archive/*T*-dark-mode-build-state.json) moved=yes ;; *) moved=$archived ;; esac
eq "archive moves the state" "$moved" yes
eq "no state after archive" "$(probe 'fix login bug')" None

(cd "$repo" && HOME=$tmp/home bash "$dir/state-ops.sh" --init --slug gh-7-x --idea 'GH-ISSUE:7 Token refresh fails' --gh-issue 7 >/dev/null)
eq "matching gh issue resumes, idea text aside" "$(probe 'GH-ISSUE:7')" True
eq "other gh issue" "$(probe 'GH-ISSUE:8 Token refresh fails')" False
echo '{"mode":"quick"}' > "$repo/.bf/sessions/build-state.json"
eq "state missing read keys, empty args" "$(probe '')" False

base_ref() { (cd "$1" && printf '' | bash "$dir/init-probe.sh" | python3 -c 'import json,sys; print(json.load(sys.stdin)["base_ref"])'); }
g() { git -C "$1" -c user.name=t -c user.email=t@t "${@:2}"; }
git init -q --bare -b main "$tmp/remote.git"
git clone -q "$tmp/remote.git" "$tmp/local" 2>/dev/null
g "$tmp/local" commit -q --allow-empty -m one && g "$tmp/local" push -q origin HEAD:main 2>/dev/null
git clone -q "$tmp/remote.git" "$tmp/other" 2>/dev/null
g "$tmp/other" commit -q --allow-empty -m two && g "$tmp/other" push -q origin HEAD:main 2>/dev/null
git -C "$tmp/local" fetch -q origin
eq "local main behind origin -> base_ref is origin/main" "$(base_ref "$tmp/local")" origin/main
eq "no origin -> base_ref is the local main" "$(base_ref "$repo")" main

[ "$fails" -eq 0 ]
