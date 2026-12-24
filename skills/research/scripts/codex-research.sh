#!/usr/bin/env bash
# Run one web researcher for /bf:research --deep --with codex.
#
# Usage: codex-research.sh --check
#        codex-research.sh <prompt_file> <out.json> [researcher|resolver]
# Settings: BF_CODEX_RESEARCH_MODEL, BF_CODEX_RESOLVER_MODEL, BF_CODEX_RESEARCH_EFFORT.
# Contract: prints one JSON object, {"status":"ok", ...} or {"status":"error","code":...,"detail":...}.
#   On ok, <out.json> holds findings in the shape of findings.schema.json. On error it is not written.
#   Codex events go to <out>.log. Codes and exits: usage and private_path 2, no_jq, failed and
#   invalid_output 1, model_rejected 3, usage_limit 4, logged_out 5, no_codex 127.
#   Codex runs read-only in an empty directory, without the user's config. Read-only stops writes. It does
#   not stop reads, so private_path refuses a prompt that names a home directory.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$here/../../../hooks/jq-lib.sh"

command -v jq >/dev/null || { echo '{"status":"error","code":"no_jq","detail":"jq is not on PATH"}'; exit 1; }
die() { jq -nc --arg c "$2" --arg d "$3" '{status:"error",code:$c,detail:$d}'; exit "$1"; }
command -v codex >/dev/null || die 127 no_codex "the codex CLI is not on PATH"

if [ "${1:-}" = --check ]; then
  codex login status >/dev/null 2>&1 || die 5 logged_out "run: codex login"
  jq -nc '{status:"ok"}'
  exit 0
fi

prompt=${1:-} out=${2:-} role=${3:-researcher}
[ -n "$prompt" ] && [ -s "$prompt" ] && [ -n "$out" ] || die 2 usage "codex-research.sh <prompt_file> <out.json> [researcher|resolver]"
case "$role" in
  researcher) model=${BF_CODEX_RESEARCH_MODEL:-gpt-6.2-sol} ;;
  resolver) model=${BF_CODEX_RESOLVER_MODEL:-gpt-6.3-astra} ;;
  *) die 2 usage "unknown role: $role" ;;
esac
if grep -Eq '(/Users|/home)/[^/[:space:]]+' "$prompt"; then
  die 2 private_path "the prompt names a home directory, and it goes to OpenAI"
fi

work=$(mktemp -d) || die 1 failed "cannot create a temp directory"
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty"
log=${out%.json}.log

codex exec --ignore-user-config --ephemeral --skip-git-repo-check --json \
  -C "$work/empty" -s read-only --web-search live \
  -m "$model" --effort "${BF_CODEX_RESEARCH_EFFORT:-medium}" \
  --output-schema "$here/findings.schema.json" -o "$work/last.json" - \
  < "$prompt" > "$log" 2>&1
rc=$?

# Only error events count. Search results sit in the same log and can hold the same words.
errors=$(jq -Rr 'fromjson? | select(.type == "turn.failed" or .type == "error") | (.error.message? // .message? // "")' "$log")
if [ "$rc" -ne 0 ]; then
  detail=$(printf '%s' "$errors" | tail -n 1 | cut -c1-300)
  [ -n "$detail" ] || detail=$(tail -n 1 "$log" | cut -c1-300)
  case "$errors" in
    *model_not_found*|*"model is not supported"*) die 3 model_rejected "$model: try codex update" ;;
    *"usage limit"*|*usage_limit*|*rate_limit*|*insufficient_quota*) die 4 usage_limit "$detail" ;;
    *"401"*|*"not logged in"*|*"Not logged in"*) die 5 logged_out "run: codex login" ;;
  esac
  die 1 failed "exit $rc: $detail"
fi

shape='(.answer | type == "string") and (.not_found | type == "array")
  and (.findings | type == "array" and all(.[]; (.claim | type == "string") and (.url_or_path | type == "string")))'
[ -f "$work/last.json" ] && jq_true "$shape" "$work/last.json" || die 1 invalid_output "codex returned no valid findings JSON"
mv "$work/last.json" "$out" || die 1 failed "cannot write $out"

tokens=$(jq -Rn '[inputs | fromjson? | select(.type == "turn.completed") | .usage | (.input_tokens // 0) + (.output_tokens // 0)] | add // 0' "$log")
jq -c --arg o "$out" --arg m "$model" --argjson t "$tokens" \
  '{status:"ok",out:$o,model:$m,findings:(.findings|length),not_found:(.not_found|length),tokens:$t}' "$out"
