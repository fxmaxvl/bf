#!/usr/bin/env bash
# target-worktree.sh: Create the worktree or clone that bf:micro uses for a change in another repo.
# Usage: bash target-worktree.sh --scratch <dir> <owner/repo> <slug> [<source>]
#        bash target-worktree.sh --reuse <checkout> <owner/repo> [<source>]
#   --scratch  Existing directory that holds the checkout. The checkout is <dir>/<repo name>.
#   <source>   Local checkout of the repo. With it the script adds a worktree to that checkout,
#              without it the script clones the repo with `gh repo clone`.
#   --reuse    Continue in an existing checkout, for a rework or a re-spawn. The script creates nothing,
#              deletes nothing and fetches nothing. It checks that <checkout> is a git checkout with a
#              branch checked out, then prints the same line as a new checkout, with that branch.
# Output: one line on stdout, the `## Target Repos` format that later phases read split on spaces:
#   `<owner/repo> <checkout> <branch> <source>`, or `<owner/repo> <checkout> <branch>` with no <source>.
#   The branch is feat/<slug>, or the first free feat/<slug>-<n> (n=2,3,...) when feat/<slug> is
#   checked out in a worktree, holds a commit that no remote has, or exists on origin. A feat/<slug>
#   with none of these is stale and the script deletes and reuses it, so no unpushed work is lost.
# Errors: exit 1 with one line on stderr when an argument is missing, a path holds whitespace (the
#   output line could not be split), the checkout path exists, with --reuse the path is not a git
#   checkout or has a detached HEAD, a fetch, clone or worktree step fails,
#   or, on the clone path, the branches of origin cannot be read.
#   Git and gh output goes to stderr.
set -euo pipefail

scratch="" reuse=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --scratch) scratch="${2:?--scratch needs a directory}"; shift 2 ;;
    --reuse)   reuse="${2:?--reuse needs a checkout}"; shift 2 ;;
    --) shift; break ;;
    -*) echo "target-worktree: unknown option $1" >&2; exit 1 ;;
    *) break ;;
  esac
done
fail() { echo "target-worktree: $*" >&2; exit 1; }

# check_line_fields <owner/repo> <path>...: the fields go on one space-separated `## Target Repos`
# line, so the repo must be <owner/repo> and no path may hold whitespace.
check_line_fields() {
  local repo=$1 p ws=$'[ \t\n]'
  shift
  [[ "$repo" == */* && "$repo" != */*/* ]] || fail "repo must be <owner/repo>: $repo"
  for p in "$@"; do
    [[ ! "$p" =~ $ws ]] || fail "path holds whitespace, so the Target Repos line cannot be split: $p"
  done
}

if [[ -n "$reuse" ]]; then
  [[ -z "$scratch" && $# -ge 1 && $# -le 2 ]] || fail "usage: target-worktree.sh --reuse <checkout> <owner/repo> [<source>]"
  repo=$1 source=${2:-}
  check_line_fields "$repo" "$reuse" "$source"
  top=$(cd "$reuse" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null) || top=""
  [[ -n "$top" && "$(cd "$reuse" && pwd -P)" == "$(cd "$top" && pwd -P)" ]] || fail "not the top of a git checkout: $reuse"
  branch=$(git -C "$reuse" branch --show-current)
  [[ -n "$branch" ]] || fail "no branch is checked out in $reuse (detached HEAD)"
  echo "$repo $reuse $branch${source:+ $source}"
  exit 0
fi

[[ -n "$scratch" && $# -ge 2 && $# -le 3 ]] || {
  echo "usage: target-worktree.sh --scratch <dir> <owner/repo> <slug> [<source>]" >&2; exit 1; }
repo=$1 slug=$2 source=${3:-}

# taken <git dir> <branch>: ask origin about a branch. ls-remote exit 2 means no such branch.
# Exit 0: origin holds it. Exit 1: origin answered that it is free. Exit 2: the probe failed, so the
# answer is unknown, and each caller decides what an unknown answer means for it.
taken() {
  local rc=0
  git -C "$1" ls-remote --exit-code --heads origin "$2" >/dev/null 2>&1 || rc=$?
  case $rc in 0) return 0 ;; 2) return 1 ;; *) return 2 ;; esac
}

checkout=$scratch/${repo##*/}
check_line_fields "$repo" "$checkout" "$source"
[[ -d "$scratch" ]] || fail "scratch dir does not exist: $scratch"
[[ ! -e "$checkout" ]] || fail "checkout path exists: $checkout"

if [[ -z "$source" ]]; then
  gh repo clone "$repo" "$checkout" -- -q >&2 || fail "gh repo clone failed for $repo"
  # Take the first name that origin does not hold.
  branch=feat/$slug n=1
  while :; do
    rc=0
    taken "$checkout" "$branch" || rc=$?
    case $rc in
      0) n=$((n + 1)); branch=feat/$slug-$n ;;
      1) break ;;
      *) fail "cannot read the branches of origin in $checkout" ;;
    esac
  done
  git -C "$checkout" checkout -q -b "$branch" >&2 || fail "cannot create $branch in $checkout"
  echo "$repo $checkout $branch"
  exit 0
fi

git -C "$source" fetch -q origin >&2 || fail "git fetch failed in $source"

if ! git -C "$source" rev-parse --verify -q origin/HEAD >/dev/null; then
  if ! git -C "$source" remote set-head origin -a >/dev/null 2>&1; then
    name=$(gh repo view "$repo" --json defaultBranchRef -q .defaultBranchRef.name) \
      || fail "cannot read the default branch of $repo"
    git -C "$source" remote set-head origin "$name" >/dev/null || fail "cannot set origin/HEAD to $name"
  fi
fi

local_has() { git -C "$source" show-ref --verify -q "refs/heads/$1"; }
remote_has() { git -C "$source" show-ref --verify -q "refs/remotes/origin/$1"; }

# in_use <branch>: a local branch, a remote-tracking branch or origin holds the name. An unknown
# answer from origin counts as free here, because the fetch above refreshed the remote-tracking refs.
in_use() {
  local rc=0
  local_has "$1" && return 0
  remote_has "$1" && return 0
  taken "$source" "$1" || rc=$?
  [[ $rc -eq 0 ]]
}

branch=feat/$slug
if local_has "$branch"; then
  # Branch -D only a stale branch: no worktree, no commit that no remote holds, no remote branch.
  # A probe that fails leaves the answer unknown, so keep.
  keep=""
  worktrees=$(git -C "$source" worktree list --porcelain) || keep=1
  # The full ref, because a tag or other ref with the same short name resolves before the branch.
  unpushed=$(git -C "$source" rev-list "refs/heads/$branch" --not --remotes) || keep=1
  grep -qxF "branch refs/heads/$branch" <<<"$worktrees" && keep=1
  [[ -z "$unpushed" ]] || keep=1
  remote_has "$branch" && keep=1
  rc=0
  taken "$source" "$branch" || rc=$?
  [[ $rc -eq 1 ]] || keep=1
  [[ -n "$keep" ]] || git -C "$source" branch -q -D "$branch" >&2
fi
if in_use "$branch"; then
  n=2
  while in_use "feat/$slug-$n"; do n=$((n + 1)); done
  branch=feat/$slug-$n
fi

git -C "$source" worktree add -q "$checkout" -b "$branch" origin/HEAD >&2 \
  || fail "git worktree add failed for $branch in $source"
echo "$repo $checkout $branch $source"
