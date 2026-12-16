#!/usr/bin/env bash
# UserPromptSubmit hook: delete the status line tip of the session, so a tip shows only until the next
# prompt. skill-suggest-stop.sh writes the tip. It runs even when BF_SUGGEST_HOOK is off, so a tip from
# before the switch does not stay on the status line.
#
# Usage: hook input JSON on stdin
# Output: none.
set -uo pipefail

hooks_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# The stop hook runs nothing when sourced. prose-lib.sh, which it sources, sets the EXIT trap that turns
# every failure into exit 0.
# shellcheck source=skill-suggest-stop.sh
. "$hooks_dir/skill-suggest-stop.sh"

prose_read_input
sid=$(prose_field .session_id)
[ -n "$sid" ] || exit 0
f=$(suggest_tip_path "$sid") || exit 0
rm -f "$f"
