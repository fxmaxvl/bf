#!/usr/bin/env bash
# Shared jq checks for the hooks and the skill scripts. Source this file. Do not execute it. It sets no shell
# options and no trap, so a caller keeps its own.
#
# Why these exist: jq 1.6 `-e` exits 0 on empty input, so `jq -e <filter>` takes the success branch on an
# empty file or an empty output. Both helpers slurp the input. Empty input slurps to [], which fails the
# `length == 1` test on every jq version. Trailing junk and a second document fail too.

# jq_true <filter> [jq args...]: succeeds when the input is exactly one JSON document and <filter> on it is
# true. Prints nothing, except jq's message on stderr when the filter does not compile (exit 3), so a bad
# filter is not mistaken for a false check. Pass --arg, --argjson and a file after the filter, as jq allows.
jq_true() {
  local f=$1 err rc; shift
  err=$(jq -se "length == 1 and (.[0] | $f)" "$@" 2>&1 >/dev/null); rc=$?
  [ "$rc" -ne 3 ] || printf '%s\n' "$err" >&2
  return "$rc"
}

# jq_one <filter> [jq args...]: prints <filter> on the input as raw text when the input is exactly one JSON
# document. Exits non-zero, and prints nothing, on empty input, on junk and on more than one document.
jq_one() {
  local f=$1; shift
  jq -ser "if length == 1 then .[0] | $f else error(\"not one JSON document\") end" "$@" 2>/dev/null
}
