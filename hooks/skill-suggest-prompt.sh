#!/usr/bin/env bash
# UserPromptSubmit hook: delete the status line tips of the session, so a tip shows only until the next
# prompt. skill-suggest-stop.sh and grammar-tip-stop.sh write the tips. It runs even when BF_SUGGEST_HOOK is
# off or BF_GRAMMAR_HOOK is not on, so a tip from before the switch does not stay on the status line.
#
# Usage: hook input JSON on stdin
# Output: none.
set -uo pipefail

hooks_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# The grammar hook sources the suggest hook, and neither runs anything when sourced. prose-lib.sh, which they
# source, sets the EXIT trap that turns every failure into exit 0.
# shellcheck source=grammar-tip-stop.sh
. "$hooks_dir/grammar-tip-stop.sh"

prose_read_input
sid=$(prose_field .session_id)
[ -n "$sid" ] || exit 0
tip_files_clear "$sid"
