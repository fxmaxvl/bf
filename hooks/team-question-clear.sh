#!/usr/bin/env bash
# UserPromptSubmit and PostToolUse (AskUserQuestion) hook: the user answered, so the question that the
# live page of a bf:team run shows is over. The hook finds the run and asks board.sh to clear it.
# board.sh checks that a question is open and that the session is the one that asked it.
# Turns that are reports from an agent or another session are not answers and change nothing.
#
# Usage: hook input JSON on stdin. Output: none. Every path exits 0, so a fault here never blocks a turn.
# No -e for the same reason.
set -uo pipefail

[ "${BF_TEAM_DASHBOARD:-}" = off ] && exit 0
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=skills/autopilot/hooks/lib.sh
source "$SCRIPT_DIR/../skills/autopilot/hooks/lib.sh" 2>/dev/null || exit 0

INPUT=$(cat)
command -v jq > /dev/null 2>&1 || exit 0
common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && root=$(dirname "$common") || root=$HOME
current="$root/.bf/team/current"
[ -f "$current" ] || exit 0
slug=$(cat "$current" 2>/dev/null) || exit 0
events="$root/.bf/team/$slug/events.jsonl"
# Cheap test first: a run that never asked a question has nothing to clear.
grep -q '"question": "[^"]' "$events" 2>/dev/null || exit 0

session=$(printf '%s' "$INPUT" | jq_one '.session_id // ""') || exit 0
prompt=$(printf '%s' "$INPUT" | jq_one '.prompt // ""') || exit 0
if [ -n "$prompt" ] && _is_agent_turn "$prompt"; then
  exit 0
fi
bash "$SCRIPT_DIR/../skills/team/scripts/board.sh" step --ask '' --from "$session" > /dev/null 2>&1
exit 0
