#!/usr/bin/env bash
# UserPromptSubmit hook: delete the status line tips of the session, so a tip shows only until the next
# prompt. skill-suggest-stop.sh and grammar-tip-stop.sh write the tips. It runs even when BF_SUGGEST_HOOK is
# off or BF_GRAMMAR_HOOK is not on, so a tip from before the switch does not stay on the status line.
#
# Usage: hook input JSON on stdin
# Output: none.
set -uo pipefail

hooks_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# tip-lib.sh brings prose-lib.sh, which sets the EXIT trap that turns every failure into exit 0.
# shellcheck source=tip-lib.sh
. "$hooks_dir/tip-lib.sh"

prose_read_input
sid=$(prose_field .session_id)
[ -n "$sid" ] || exit 0
tip_files_clear "$sid"
