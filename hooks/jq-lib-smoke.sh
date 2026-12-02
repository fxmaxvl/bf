#!/usr/bin/env bash
# Smoke test for jq-lib.sh, and for the empty-input check in tag-citations.sh, which has no smoke of its own.
#
# Usage: jq-lib-smoke.sh
# Output: one PASS/FAIL line per case; exit 0 when every case passes, 1 otherwise.
# The empty-input cases fail on jq 1.8 for a bare `jq -e` check too. Run this with a jq 1.6 binary first
# on PATH to see them tell the two forms apart (skills/SMOKE-TESTS.md).
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$here/jq-lib.sh"

fails=0
eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }
yn() { if "$@"; then echo yes; else echo no; fi; }

eq "jq_true: one document, true filter" "$(printf '{"a":1}' | yn jq_true '.a == 1')" yes
eq "jq_true: one document, false filter" "$(printf '{"a":1}' | yn jq_true '.a == 2')" no
eq "jq_true: empty input fails" "$(printf '' | yn jq_true '.')" no
eq "jq_true: whitespace-only input fails" "$(printf ' \n' | yn jq_true '.')" no
eq "jq_true: trailing junk fails" "$(printf '{"a":1} junk' | yn jq_true '.')" no
eq "jq_true: two documents fail" "$(printf '{"a":1}{"a":1}' | yn jq_true '.a == 1')" no
eq "jq_true: null fails the bare check" "$(printf 'null' | yn jq_true '.')" no
eq "jq_true: prints nothing" "$(printf '{"a":1}' | jq_true '.'; printf 'x' | jq_true '.')" ""
eq "jq_true: takes --arg after the filter" "$(printf '{"a":"v"}' | yn jq_true '.a == $x' --arg x v)" yes
t=$(mktemp) && : > "$t"
eq "jq_true: reads an empty file and fails" "$(yn jq_true '.' "$t")" no
printf '{"a":1}' > "$t"
eq "jq_true: reads a file" "$(yn jq_true '.a == 1' "$t")" yes
eq "jq_true: a filter that does not compile prints jq's error" "$(printf '{}' | jq_true '.a ==' 2>&1 >/dev/null | grep -c 'compile')" 1
eq "jq_true: a false check prints nothing on stderr" "$(printf '{}' | jq_true '.a == 1' 2>&1)" ""
rm -f "$t"

eq "jq_one: prints the raw value" "$(printf '{"p":"hi"}' | jq_one '.p')" hi
eq "jq_one: empty input fails" "$(printf '' | yn jq_one '.p')" no
eq "jq_one: trailing junk fails and prints nothing" "$(printf '{"p":"hi"} x' | jq_one '.p' || echo failed)" failed
eq "jq_one: two documents fail" "$(printf '{"p":1}{"p":2}' | jq_one '.p' || echo failed)" failed

tag=$here/../skills/research/scripts/tag-citations.sh
eq "tag-citations: empty stdin exits 2" "$(printf '' | bash "$tag" >/dev/null 2>&1; echo $?)" 2
eq "tag-citations: an empty array passes through" "$(printf '[]' | bash "$tag" 2>/dev/null)" "[]"

[ "$fails" -eq 0 ]
