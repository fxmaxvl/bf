#!/usr/bin/env bash
# Run a cross-agent bundle with the Codex CLI.
#
# Usage: codex.sh <bundle_dir> <project_root>
# Contract: feeds <bundle_dir>/prompt.md to `codex exec` on stdin, writes the agent's last message to
#   <bundle_dir>/result.md and its full output to <bundle_dir>/run.log, and exits with codex's status.
#   Exit 127 when codex is not on PATH. Exit 2, with codex never started and no run.log, on wrong
#   arguments, a missing prompt.md, or a manifest.json without plugin_root or with a sandbox other than
#   read-only or workspace-write. The sandbox is the manifest's: workspace-write lets the skill write under
#   the project root (its .bf/ artifacts), read-only lets it write nothing. Neither has network, so gh and
#   remote git calls fail.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../../../hooks/jq-lib.sh"

[ $# -eq 2 ] || { echo "usage: codex.sh <bundle_dir> <project_root>" >&2; exit 2; }
bundle=$1; root=$2
command -v codex >/dev/null || { echo "codex CLI not found on PATH" >&2; exit 127; }
[ -f "$bundle/prompt.md" ] || { echo "$bundle/prompt.md is missing" >&2; exit 2; }
# Exported so the agent can run the skill's `bash "${CLAUDE_PLUGIN_ROOT}/..."` lines as written. An empty
# value would point those lines at /skills/..., so a manifest without one stops the run here.
# jq_one refuses an empty or broken manifest. The emptiness test catches "plugin_root": "" and a missing key.
plugin_root=$(jq_one '.plugin_root | strings' "$bundle/manifest.json") && [ -n "$plugin_root" ] \
  || { echo "$bundle/manifest.json is missing or has no plugin_root" >&2; exit 2; }
sandbox=$(jq -r '.sandbox // "workspace-write"' "$bundle/manifest.json")
case "$sandbox" in read-only|workspace-write) ;; *) echo "$bundle/manifest.json has sandbox '$sandbox'" >&2; exit 2 ;; esac

CLAUDE_PLUGIN_ROOT=$plugin_root \
  codex exec -C "$root" -s "$sandbox" -o "$bundle/result.md" - \
  < "$bundle/prompt.md" > "$bundle/run.log" 2>&1
