#!/usr/bin/env bash
# Smoke cases for landscape.sh against throwaway repos.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/landscape.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_AUTHOR_NAME=smoke GIT_AUTHOR_EMAIL=smoke@example.com
export GIT_COMMITTER_NAME=smoke GIT_COMMITTER_EMAIL=smoke@example.com

pass=0
check() {
  if python3 -c "import json,sys; d=json.load(sys.stdin); sys.exit(0 if ($2) else 1)" <<<"$3"; then
    pass=$((pass + 1))
  else
    echo "FAIL: $1"; echo "  got: $3"; exit 1
  fi
}

code="$tmp/code repo (#1)"
mkdir -p "$code/openspec/specs/auth" "$code/openspec/changes/add-login" "$code/openspec/changes/archive" "$code/.bf/conventions"
( cd "$code" && git init -q -b main && printf 'x\n' > AGENTS.md && printf 'r\n' > .bf/conventions/api.md \
  && git add . && git commit -qm init && git remote add origin git@github.com:acme/code.git )

brain="$tmp/brain"
mkdir -p "$brain/.specify" "$brain/specs/001-search" "$brain/docs/adr"
printf 's\n' > "$brain/specs/001-search/spec.md"
printf '# ADR\n' > "$brain/docs/adr/0001-use-sdd.md"
( cd "$brain" && git init -q -b main && git add . && git commit -qm init )

trunk="$tmp/trunk repo"
mkdir -p "$trunk" && ( cd "$trunk" && git init -q -b trunk && printf 'x\n' > x.txt && git add . && git commit -qm init )

printf '%s\n' "$code" "$brain" "$tmp/nope" "" > "$tmp/paths.txt"
out=$(bash "$SCRIPT" < "$tmp/paths.txt")

check "three repos, blank line skipped" "len(d['repos'])==3" "$out"
check "remote parsed" "d['repos'][0]['remote']=='acme/code'" "$out"
check "openspec found with active change only" "d['repos'][0]['frameworks']['openspec']['active_changes']==['add-login'] and d['repos'][0]['frameworks']['openspec']['specs']==['auth']" "$out"
check "rule files found" "any(p.endswith('AGENTS.md') for p in d['repos'][0]['rules'])" "$out"
check "bf conventions listed" "d['repos'][0]['bf_conventions'][0].endswith('api.md')" "$out"
check "spec kit found" "d['repos'][1]['frameworks']['spec_kit']['feature_specs']==['001-search']" "$out"
check "adr dir found" "d['repos'][1]['adr']['dir']=='docs/adr' and d['repos'][1]['adr']['count']==1" "$out"
check "missing path reported" "d['repos'][2]['error']=='missing'" "$out"
out=$(printf '%s\n' "$brain" "$trunk" | bash "$SCRIPT")
check "default branch without origin/HEAD, unknown is empty" "d['repos'][0]['default_branch']=='main' and d['repos'][1]['default_branch']==''" "$out"
check "cli flags present" "isinstance(d['openspec_cli'],bool)" "$out"

echo "landscape-smoke: $pass passed"
