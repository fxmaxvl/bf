#!/usr/bin/env bash
# Shared helpers of the tip hooks: the status line tip files and the TypeSafe call. Source this file. Do not
# execute it. skill-suggest-stop.sh, grammar-tip-stop.sh and skill-suggest-prompt.sh source it. It brings
# prose-lib.sh, which sets the EXIT trap that turns every failure into exit 0. Do not replace the trap.

_tip_hooks_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=prose-lib.sh
. "$_tip_hooks_dir/prose-lib.sh"

TIP_TS_ASK=${TYPESAFE_ASK:-$_tip_hooks_dir/../skills/typesafe/scripts/typesafe-ask.sh}
TIP_TS_TIMEOUT=3

# The root of each hook that writes tip files. tip_files_clear deletes from both.
tip_suggest_root() { printf '%s' "${BF_SUGGEST_LOG_ROOT:-$HOME/.bf/suggest}"; }
tip_grammar_root() { printf '%s' "${BF_GRAMMAR_ROOT:-$HOME/.bf/grammar}"; }

# tip_path <root> <session_id>: prints the path of the status line file of the session, or fails when nothing
# is left of the id after sanitizing. The path is a contract with the status line snippet in the README:
# <root>/tip/<session id>, with the id cut to letters, digits, _ and -. A path change breaks every status
# line that reads it.
tip_path() {
  local sid
  sid=$(printf '%s' "$2" | tr -cd 'A-Za-z0-9_-')
  [ -n "$sid" ] || return 1
  printf '%s/tip/%s' "$1" "$sid"
}

# tip_file_write <file> <text>: writes the text to a status line tip file, so a status line can show it until
# the next prompt. skill-suggest-prompt.sh deletes it. Files older than a day go first, because the tip of
# the last turn of a session is never deleted by a prompt. A failed check writes nothing. The text is plain.
tip_file_write() {
  local f=$1 dir
  dir=$(dirname "$f")
  [ ! -L "$dir" ] && [ ! -L "$(dirname "$dir")" ] || return 0
  # Both levels get their own mkdir, so -m on the deepest level of each call is the intent.
  # shellcheck disable=SC2174
  mkdir -p -m 700 "$(dirname "$dir")" 2>/dev/null && mkdir -p -m 700 "$dir" 2>/dev/null || return 0
  find "$dir" -type f -mtime +1 -delete 2>/dev/null
  [ ! -L "$f" ] || return 0
  printf '%s\n' "$2" > "$f" 2>/dev/null || rm -f "$f"
}

# tip_files_clear <session_id>: deletes every tip file of the session. This is the one list of the tip roots.
tip_files_clear() {
  local root f
  for root in "$(tip_suggest_root)" "$(tip_grammar_root)"; do
    f=$(tip_path "$root" "$1") || continue
    rm -f "$f"
  done
}

# ts_outcome <questions json> <state json> <answer check>: asks TypeSafe and prints one outcome:
# "answer<TAB><answers json>", "fallback" or "silent". The answer check is a jq filter that the answers must
# satisfy. This function owns the exit-code table of skills/typesafe/scripts/typesafe-ask.sh. Exit 3 of that
# script means unavailable (off, no key, timeout, HTTP error, no answers), and only that is "fallback". The
# script also exits 3 when its own input is bad (questions that are not JSON, a missing state file, no temp
# file). Those are bugs of the caller, so this function checks both inputs first and answers "silent"
# instead of hiding the bug behind a fallback.
ts_outcome() {
  local q s ans rc=0
  q=$(mktemp "${TMPDIR:-/tmp}/bf-tip.XXXXXX" 2>/dev/null) || { printf 'silent\n'; return 0; }
  s=$(mktemp "${TMPDIR:-/tmp}/bf-tip.XXXXXX" 2>/dev/null) || { rm -f "$q"; printf 'silent\n'; return 0; }
  printf '%s\n' "$1" > "$q"
  printf '%s\n' "$2" > "$s"
  if jq_true '.' "$q" && jq_true '.' "$s"; then
    ans=$(bash "$TIP_TS_ASK" --questions "$q" --state "$s" --timeout "$TIP_TS_TIMEOUT" 2>/dev/null) || rc=$?
  else
    rc=2
  fi
  rm -f "$q" "$s"
  case $rc in
    0) if printf '%s' "$ans" | jq_true "$3"
       then printf 'answer\t%s\n' "$ans"; else printf 'silent\n'; fi ;;
    3) printf 'fallback\n' ;;
    *) printf 'silent\n' ;;
  esac
}

# tip_stop_guard: the checks that both Stop hooks make after they read the input. It exits the hook with 0
# when the session id is empty, the turn belongs to a sub-agent, or a Stop hook is already active. Otherwise it
# sets TIP_SID. Call it in the main function, never in a subshell, because the exit must end the hook. It
# needs PROSE_INPUT, so call prose_read_input first.
tip_stop_guard() {
  local agent active
  TIP_SID=$(prose_field .session_id)
  [ -n "$TIP_SID" ] || exit 0
  agent=$(prose_field .agent_id)
  [ -z "$agent" ] || exit 0
  active=$(prose_field .stop_hook_active)
  [ "$active" != true ] || exit 0
}
