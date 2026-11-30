#!/usr/bin/env bash
# Smoke check for scope.sh untracked-file and quoted-name handling, run against a throwaway repo.
#
# Usage: scope-smoke.sh
# Contract: exits 0 when every case passes, 1 otherwise; prints one PASS/FAIL line per case.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
scope="$here/scope.sh"
command -v jq >/dev/null || { echo "FAIL jq is required"; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0

check() { # name, condition-exit-status
  if [ "$2" = 0 ]; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi
}
has()  { jq -se --arg f "$2" 'length == 1 and (.[0] | .files | index($f) != null)' <<< "$1" >/dev/null; }
mode() { jq -r .mode <<< "$1"; }

new_repo() {
  rm -rf "$tmp/r"; mkdir "$tmp/r"; cd "$tmp/r" || exit 1
  git init -q . && git config user.email t@t && git config user.name t
  echo base > a.txt; echo ignored.log > .gitignore
  git add . && git commit -qm init
}

new_repo
echo change >> a.txt
echo n > n.txt; echo s > "sp ace.txt"; echo e > "é.txt"
mkdir .bf; echo x > .bf/x.md; echo i > ignored.log
out=$(bash "$scope" --with-diff --with-untracked)
ok=0
[ "$(mode "$out")" = working ] || ok=1
for f in a.txt n.txt "sp ace.txt" "é.txt"; do has "$out" "$f" || ok=1; done
has "$out" .bf/x.md && ok=1
has "$out" ignored.log && ok=1
check "working: tracked + untracked, skips .bf and ignored" $ok

ok=0; jq -se --arg f n.txt 'length == 1 and (.[0] | .whitespace_only_files | index($f) == null)' <<< "$out" >/dev/null || ok=1
check "working: new text file is not whitespace-only" $ok

new_repo; echo n > n.txt
out=$(bash "$scope" --with-diff --with-untracked)
ok=0; [ "$(mode "$out")" = working ] && has "$out" n.txt || ok=1
check "working: untracked-only tree" $ok

out=$(bash "$scope" --with-diff)
ok=0; [ "$(mode "$out")" = branch ] || ok=1
check "without --with-untracked: untracked-only tree falls to branch" $ok

mkdir .bf; echo x > .bf/x.md
out=$(bash "$scope" --with-diff --with-untracked n.txt)
ok=0; [ "$(mode "$out")" = paths ] && has "$out" n.txt || ok=1
check "paths: names an untracked file" $ok

echo q > "it's#1(x).txt"
out=$(printf '%s\n' "it's#1(x).txt" | bash "$scope" --with-diff --with-untracked -)
ok=0; [ "$(mode "$out")" = paths ] && has "$out" "it's#1(x).txt" || ok=1
check "stdin: target with quote, parentheses and # arrives intact" $ok

out=$(bash "$scope" --with-diff --with-untracked .)
ok=0; has "$out" .bf/x.md && ok=1; has "$out" n.txt || ok=1
check "paths: '.' skips .bf" $ok

# git C-quotes these names in the `diff --git` header even with core.quotePath=false.
new_repo
tab=$(printf 't\tab.txt'); ctl=$(printf 'c\001tl.txt'); nl=$(printf 'n\nl.txt')
echo q > 'q"x.txt'; git add . && git commit -qm quoted
echo change >> 'q"x.txt'; echo t > "$tab"; echo c > "$ctl"; echo l > "$nl"; echo b > 'b\s.txt'
out=$(bash "$scope" --with-diff --with-untracked)
ok=0
for f in 'q"x.txt' "$tab" "$ctl" "$nl" 'b\s.txt'; do
  has "$out" "$f" || ok=1
  jq -se --arg f "$f" 'length == 1 and (.[0] | [.hunks[] | select(.file == $f)] | length == 1)' <<< "$out" >/dev/null || ok=1
  jq -se --arg f "$f" 'length == 1 and (.[0] | .whitespace_only_files | index($f) == null)' <<< "$out" >/dev/null || ok=1
done
jq -se 'length == 1 and (.[0] | .file_count == (.files | length))' <<< "$out" >/dev/null || ok=1
check "working: quoted, tab, control-byte, newline and backslash names keep files, hunks and file_count" $ok

# Path splitting and option injection: a path with a space stays whole, one path per line splits
# on newlines only, and a range-looking target never reaches git as an option.
new_repo
echo s > "my notes.txt"; echo b > b.txt; git add . && git commit -qm spaced
echo more >> "my notes.txt"; echo more >> b.txt; echo more >> a.txt
out=$(printf '%s\n' "my notes.txt" | bash "$scope" --with-untracked -)
ok=0; [ "$(mode "$out")" = paths ] && has "$out" "my notes.txt" || ok=1
check "stdin: a path with a space stays one path" $ok
out=$(printf '%s\n%s\n' "my notes.txt" b.txt | bash "$scope" -)
ok=0; has "$out" "my notes.txt" && has "$out" b.txt || ok=1
check "stdin: one path per line" $ok
out=$(bash "$scope" "a.txt b.txt")
ok=0; has "$out" a.txt && has "$out" b.txt || ok=1
check "positional: space-separated paths still split" $ok
out=$(printf '%s\n' "--output=../pwned..txt" | bash "$scope" --with-diff -)
ok=0; [ ! -e "$tmp/pwned..txt" ] || ok=1
check "stdin: a target that starts with - never reaches git diff as an option" $ok

exit $fail
