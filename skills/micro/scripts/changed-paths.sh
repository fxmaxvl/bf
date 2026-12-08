#!/usr/bin/env bash
# changed-paths.sh: Write the `## Changed Paths` block of a bf:micro run that targets other repos.
# Usage: bash changed-paths.sh <session_log>
# Input: the `## Target Repos` block of <session_log>, one `<owner/repo> <checkout> <branch> [<source>]`
#   line per repo, as target-worktree.sh prints it.
# Output: the block `## Changed Paths` in <session_log>, written through write-block.sh. It holds one
#   line per entry of `git diff --name-status -M -C origin/HEAD...HEAD` in each checkout, so it covers
#   committed work only:
#     `<owner/repo> <status> <type> <path>`
#     `<owner/repo> <status> <type> <old> -> <new>`   (status R or C, which carry two paths)
#   <type> is docs for a path that ends in .md, .mdx, .rst or .adoc, else code. An R or C entry is docs
#   only when both paths are. A path that git still quotes (it holds a double quote, a backslash or a
#   control character) is code.
#   stdout is one line: `docs_only=true` when the block has at least one line and every line is docs,
#   else `docs_only=false`. An empty Target Repos block writes nothing. An empty diff writes the bare
#   header. Both print false.
# Errors: exit 1 with one line on stderr when the log is missing or a diff fails.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
feature_scripts=$dir/../../feature/scripts

log=${1:-}
[[ -n "$log" && -f "$log" ]] || { echo "usage: changed-paths.sh <session_log>" >&2; exit 1; }

repos=$(bash "$feature_scripts/read-block.sh" "$log" --block "## Target Repos")
if [[ -z "$repos" ]]; then
  echo "docs_only=false"
  exit 0
fi

is_docs() {
  case "$1" in
    '"'*) return 1 ;;
    *.md|*.mdx|*.rst|*.adoc) return 0 ;;
    *) return 1 ;;
  esac
}

body=""
any_code=""
while IFS= read -r line; do
  [[ -n "$line" ]] || continue
  read -r name checkout _ <<<"$line"
  entries=$(git -C "$checkout" -c core.quotePath=false diff --name-status -M -C origin/HEAD...HEAD) \
    || { echo "changed-paths: git diff failed in $checkout" >&2; exit 1; }
  while IFS=$'\t' read -r status p1 p2; do
    [[ -n "$status" ]] || continue
    case "$status" in
      R*|C*) paths="$p1 -> $p2"; if is_docs "$p1" && is_docs "$p2"; then type=docs; else type=code; fi ;;
      *) paths=$p1; if is_docs "$p1"; then type=docs; else type=code; fi ;;
    esac
    [[ "$type" == docs ]] || any_code=1
    body="$body$name $status $type $paths"$'\n'
  done <<<"$entries"
done <<<"$repos"

printf '%s' "$body" | bash "$feature_scripts/write-block.sh" "$log" --block "## Changed Paths"

if [[ -n "$body" && -z "$any_code" ]]; then echo "docs_only=true"; else echo "docs_only=false"; fi
