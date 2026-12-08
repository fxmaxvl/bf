#!/usr/bin/env bash
# Smoke test for changed-paths.sh against local bare origins.
#
# Usage: changed-paths-smoke.sh
# Output: one PASS/FAIL line per case. Exit 0 when every case passes, 1 otherwise.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$dir/changed-paths.sh
write_block=$dir/../../feature/scripts/write-block.sh
read_block=$dir/../../feature/scripts/read-block.sh
tmp=$(mktemp -d) && [ -n "$tmp" ] && tmp=$(cd "$tmp" && pwd -P) || { echo "ABORT: cannot create a temp directory" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

fails=0
eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }

n=0
new_repo() { # name: a clone of a bare origin with a base commit, origin/HEAD set, on branch work
  n=$((n+1))
  local seed=$tmp/s$n bare=$tmp/$1.git
  git init -q --bare -b main "$bare"
  git init -q -b main "$seed"
  git -C "$seed" remote add origin "$bare"
  printf 'one\ntwo\nthree\nfour\nfive\nsix\n' > "$seed/a.md"
  printf 'doc\n' > "$seed/b.rst"
  printf 'code\n' > "$seed/c.js"
  git -C "$seed" add . && git -C "$seed" commit -qm base && git -C "$seed" push -q origin main
  git clone -q "$bare" "$tmp/$1"
  git -C "$tmp/$1" checkout -q -b work
}
commit() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }
session() { # log, then "<owner/repo> <checkout>" lines
  log=$tmp/log$n.md
  printf '## Plan\n\nkeep me\n' > "$log"
  [ $# -eq 0 ] && return 0
  printf '%s\n' "$@" | bash "$write_block" "$log" --block "## Target Repos"
}
body_of() { bash "$read_block" "$log" --block "$1" | awk 'NF || seen { seen = 1; print }'; }
changed() { body_of "## Changed Paths"; }

new_repo r1
log=$tmp/nolog.md; printf '## Plan\n\nkeep me\n' > "$log"
eq "no Target Repos: docs_only=false" "$(bash "$script" "$log")" "docs_only=false"
eq "no Target Repos: no block written" "$(grep -c '^## Changed Paths' "$log" || true)" "0"

session "o/r1 $tmp/r1 feat/s"
eq "empty diff: docs_only=false" "$(bash "$script" "$log")" "docs_only=false"
eq "empty diff: bare header" "$(grep -c '^## Changed Paths' "$log")/$(changed | wc -c | tr -d ' ')" "1/0"

new_repo r2
echo more >> "$tmp/r2/a.md"; echo more >> "$tmp/r2/b.rst"; commit "$tmp/r2" docs
session "o/r2 $tmp/r2 feat/s"
eq "docs only: docs_only=true" "$(bash "$script" "$log")" "docs_only=true"
eq "docs only: lines" "$(changed)" "o/r2 M docs a.md
o/r2 M docs b.rst"

new_repo r3
echo more >> "$tmp/r3/a.md"; echo more >> "$tmp/r3/c.js"; commit "$tmp/r3" mixed
session "o/r3 $tmp/r3 feat/s"
eq "docs and code: docs_only=false" "$(bash "$script" "$log")" "docs_only=false"
eq "docs and code: lines" "$(changed)" "o/r3 M docs a.md
o/r3 M code c.js"

new_repo r4
git -C "$tmp/r4" mv a.md d.md; commit "$tmp/r4" rename
session "o/r4 $tmp/r4 feat/s"
eq "rename docs to docs: docs_only=true" "$(bash "$script" "$log")" "docs_only=true"
eq "rename docs to docs: line" "$(changed)" "o/r4 R100 docs a.md -> d.md"

new_repo r5
git -C "$tmp/r5" mv a.md a.txt; commit "$tmp/r5" rename
session "o/r5 $tmp/r5 feat/s"
eq "rename docs to code: docs_only=false" "$(bash "$script" "$log")" "docs_only=false"
eq "rename docs to code: line" "$(changed)" "o/r5 R100 code a.md -> a.txt"

new_repo r6
cp "$tmp/r6/a.md" "$tmp/r6/copy.md"; echo more >> "$tmp/r6/a.md"; commit "$tmp/r6" copy
session "o/r6 $tmp/r6 feat/s"
bash "$script" "$log" >/dev/null
eq "copy: two-path form" "$(changed | grep -c ' C[0-9]* docs a.md -> copy.md$')" "1"

new_repo r7
echo more >> "$tmp/r7/a.md"; commit "$tmp/r7" docs
new_repo r8
echo more >> "$tmp/r8/c.js"; commit "$tmp/r8" code
session "o/r7 $tmp/r7 feat/s" "o/r8 $tmp/r8 feat/s"
eq "two repos, one with code: docs_only=false" "$(bash "$script" "$log")" "docs_only=false"
eq "two repos: lines of both repos" "$(changed)" "o/r7 M docs a.md
o/r8 M code c.js"

new_repo r9
echo more >> "$tmp/r9/a.md"; commit "$tmp/r9" docs
session "o/r9 $tmp/r9 feat/s"
bash "$script" "$log" >/dev/null
bash "$script" "$log" >/dev/null
eq "rerun: block replaced, not duplicated" "$(grep -c '^## Changed Paths' "$log")/$(changed | wc -l | tr -d ' ')" "1/1"
eq "rerun: other blocks kept" "$(body_of "## Plan")" "keep me"

new_repo r10
printf 'x\n' > "$tmp/r10/my notes.md"; commit "$tmp/r10" space
session "o/r10 $tmp/r10 feat/s"
eq "path with a space: docs_only=true" "$(bash "$script" "$log")" "docs_only=true"
eq "path with a space: written as is" "$(changed)" "o/r10 A docs my notes.md"

new_repo r11
printf 'x\n' > "$tmp/r11/q\"uote.md"; commit "$tmp/r11" quoted
session "o/r11 $tmp/r11 feat/s"
eq "path git quotes: docs_only=false" "$(bash "$script" "$log")" "docs_only=false"

session "o/r1 $tmp/missing-checkout feat/s"
rc=0; bash "$script" "$log" >/dev/null 2>&1 || rc=$?
eq "diff failure: exit 1" "$rc" "1"

[ "$fails" -eq 0 ] || { echo "$fails case(s) failed"; exit 1; }
