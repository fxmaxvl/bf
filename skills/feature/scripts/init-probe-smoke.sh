#!/usr/bin/env bash
# Smoke test for init-probe.sh's state_matches, --team, --rework, archive_done and base_ref against throwaway repos.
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
eq "--team does not break the match" "$(probe '--quick --team add dark mode')" True
eq "--rework does not break the match" "$(probe '--quick --rework add dark mode')" True
field() { (cd "$repo" && printf '%s' "$1" | bash "$dir/init-probe.sh" | python3 -c "import json,sys; print(json.load(sys.stdin)['$2'])"); }
eq "--team sets team" "$(field '--quick --team add dark mode' team)" True
eq "--team is stripped from idea" "$(field '--team add dark mode' idea)" "add dark mode"
eq "no --team -> team false" "$(field 'add dark mode' team)" False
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
git init -q -b main "$tmp/local"
g "$tmp/local" commit -q --allow-empty -m one
eq "no origin -> base_ref is the local main" "$(base_ref "$tmp/local")" main
git init -q --bare -b main "$tmp/remote.git"
git -C "$tmp/local" remote add origin "$tmp/remote.git"
git -C "$tmp/local" push -q origin main
git -C "$tmp/local" fetch -q origin
eq "origin/main exists -> base_ref is origin/main" "$(base_ref "$tmp/local")" origin/main
git -C "$tmp/local" push -q origin main:trunk
git -C "$tmp/local" remote set-head origin trunk
eq "origin/HEAD outranks a local main" "$(base_ref "$tmp/local")" origin/trunk
eq "base_ref matches changed-packages.sh" "$(base_ref "$tmp/local")" "$(cd "$tmp/local" && bash "$dir/changed-packages.sh" | python3 -c 'import json,sys; print(json.load(sys.stdin)["base"])')"

rw=$tmp/rework
mkdir -p "$rw" && git -C "$rw" init -q
rwfield() { (cd "$rw" && printf '%s' "$1" | bash "$dir/init-probe.sh" | python3 -c "import json,sys; print(json.load(sys.stdin)['$2'])"); }
rwstate() { (cd "$rw" && HOME=$tmp/home bash "$dir/state-ops.sh" "$@" >/dev/null); }
eq "--rework sets rework" "$(rwfield '--team --rework add dark mode' rework)" True
eq "--rework is stripped from idea" "$(rwfield '--team --rework add dark mode' idea)" "add dark mode"
eq "no --rework -> rework false" "$(rwfield 'add dark mode' rework)" False
eq "no state, --team -> no archive_done" "$(rwfield '--team fix x' archive_done)" False
(cd "$rw" && HOME=$tmp/home bash "$dir/state-ops.sh" --init --slug fix-x --idea 'fix x' --mode micro >/dev/null)
rwstate phase=done
eq "done state + --team -> archive_done" "$(rwfield '--team fix x' archive_done)" True
eq "done state + --rework -> archive_done" "$(rwfield '--rework fix x' archive_done)" True
eq "done state, no flag -> no archive" "$(rwfield 'fix x' archive_done)" False
rwstate phase=execute
eq "in-progress state + --team resumes" "$(rwfield '--team fix x' archive_done)" False
eq "in-progress state keeps has_state" "$(rwfield '--team fix x' has_state)" True
rwstate phase=done
(cd "$rw" && bash "$dir/state-ops.sh" --archive >/dev/null)
eq "archived done state leaves no state" "$(rwfield '--team --rework fix x' has_state)" False
mkdir -p "$rw/.bf/sessions" && printf '{bad' > "$rw/.bf/sessions/build-state.json"
eq "corrupt state + --team -> no archive_done" "$(rwfield '--team fix x' archive_done)" False

[ "$fails" -eq 0 ]
