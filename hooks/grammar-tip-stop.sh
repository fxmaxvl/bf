#!/usr/bin/env bash
# Stop hook, off by default: check the last user prompt for one English grammar mistake and show it as a
# one-line tip. It adds no Claude turn and exits 0 on every path, because Claude Code reads exit 2 from a
# Stop hook as a block.
#
# Usage: hook input JSON on stdin
# Output: none, or one JSON object with a systemMessage key.
set -uo pipefail

# Found from this file, never from CLAUDE_PLUGIN_ROOT, so the hook also runs outside Claude Code.
hooks_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# The suggest hook runs nothing when sourced. It brings prose-lib.sh, which sets the EXIT trap that turns
# every failure into exit 0, and the transcript scan, the TypeSafe call and the tip writer.
# shellcheck source=skill-suggest-stop.sh
. "$hooks_dir/skill-suggest-stop.sh"

grammar_main() {
  [ "${BF_GRAMMAR_HOOK:-}" = on ] || exit 0
  prose_read_input
  local sid agent active
  sid=$(prose_field .session_id)
  [ -n "$sid" ] || exit 0
  agent=$(prose_field .agent_id)
  [ -z "$agent" ] || exit 0
  active=$(prose_field .stop_hook_active)
  [ "$active" != true ] || exit 0
  exit 0
}

# Run only when executed. A smoke case sources the file to call one function.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then grammar_main; fi
