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

# Every limit of the hook is here, so the docs can describe them in words and need no copy of a number.
GRAMMAR_MIN_WORDS=3
GRAMMAR_LINE_CHARS=200

# The jq program of grammar_text. A prompt of a slash command holds the args between two tags, and the scan
# may have cut the closing tag. Wrapper tags and the pasted-text placeholder are not the words of the user.
read -r -d '' GRAMMAR_TEXT_JQ <<'JQ' || true
(if test("<command-name>") then ((match("<command-args>(.*?)(</command-args>|\\z)"; "p") | .captures[0].string) // "") else . end)
| gsub("<system-reminder>.*?(</system-reminder>|\\z)"; ""; "p")
| gsub("<command-[a-z-]+>.*?</command-[a-z-]+>"; ""; "p")
| gsub("\\[Pasted text #[0-9]+[^\\]]*\\]"; "")
| gsub("^\\s+|\\s+$"; "")
| if ([splits("\\s+") | select(. != "")] | length) < $min then "" else . end
JQ

# grammar_text <prompt>: prints the text to check, or nothing when fewer words than the minimum are left.
grammar_text() {
  printf '%s' "$1" | jq -Rsj --argjson min "$GRAMMAR_MIN_WORDS" "$GRAMMAR_TEXT_JQ" 2>/dev/null
}

# grammar_answer: reads the raw model output on stdin and prints the hook output object, or nothing. The text
# is untrusted and goes to a status line, so control characters go first. Only one line that holds an arrow
# and fits the limit in characters passes. The text skips the prose lint, because it quotes the user.
grammar_answer() {
  LC_ALL=C tr '\t' ' ' | LC_ALL=C tr -d '\000-\010\013-\037\177' | jq -Rsc --argjson max "$GRAMMAR_LINE_CHARS" '
    split("\n") | map(sub("^ +"; "") | sub(" +$"; "")) | map(select(. != ""))
    | if length == 1 and .[0] != "NONE" and (.[0] | contains(" -> ")) and (.[0] | length) <= $max
      then {systemMessage: ("English: " + .[0])} else empty end' 2>/dev/null
}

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
