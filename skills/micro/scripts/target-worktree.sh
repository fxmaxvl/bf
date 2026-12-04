#!/usr/bin/env bash
# target-worktree.sh: Create the worktree or clone that bf:micro uses for a change in another repo.
# Usage: bash target-worktree.sh --scratch <dir> <owner/repo> <slug> [<source>]
#   --scratch  Existing directory that holds the checkout. The checkout is <dir>/<repo name>.
#   <source>   Local checkout of the repo. With it the script adds a worktree to that checkout,
#              without it the script clones the repo with `gh repo clone`.
# Output: one line on stdout, the `## Target Repos` format that later phases read split on spaces:
#   `<owner/repo> <checkout> <branch> <source>`, or `<owner/repo> <checkout> <branch>` with no <source>.
#   The branch is feat/<slug>, or the first free feat/<slug>-<n> (n=2,3,...) when feat/<slug> is
#   checked out in a worktree, holds a commit that no remote has, or exists on origin. A feat/<slug>
#   with none of these is stale and the script deletes and reuses it, so no unpushed work is lost.
# Errors: exit 1 with one line on stderr when an argument is missing, a path holds whitespace (the
#   output line could not be split), the checkout path exists, or a fetch, clone or worktree step fails.
#   Git and gh output goes to stderr.
set -euo pipefail

scratch=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --scratch) scratch="${2:?--scratch needs a directory}"; shift 2 ;;
    --) shift; break ;;
    -*) echo "target-worktree: unknown option $1" >&2; exit 1 ;;
    *) break ;;
  esac
done
[[ -n "$scratch" && $# -ge 2 && $# -le 3 ]] || {
  echo "usage: target-worktree.sh --scratch <dir> <owner/repo> <slug> [<source>]" >&2; exit 1; }
repo=$1 slug=$2 source=${3:-}

fail() { echo "target-worktree: $*" >&2; exit 1; }

[[ "$repo" == */* && "$repo" != */*/* ]] || fail "repo must be <owner/repo>: $repo"
checkout=$scratch/${repo##*/}
ws=$'[ \t\n]'
for p in "$checkout" "$source"; do
  [[ ! "$p" =~ $ws ]] || fail "path holds whitespace, so the Target Repos line cannot be split: $p"
done
[[ -d "$scratch" ]] || fail "scratch dir does not exist: $scratch"
[[ ! -e "$checkout" ]] || fail "checkout path exists: $checkout"

if [[ -z "$source" ]]; then
  gh repo clone "$repo" "$checkout" -- -q >&2 || fail "gh repo clone failed for $repo"
  # Take the first name that origin does not hold. ls-remote exit 2 means no such branch.
  branch=feat/$slug n=1
  while :; do
    rc=0
    git -C "$checkout" ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1 || rc=$?
    [[ $rc -ne 0 ]] || { n=$((n + 1)); branch=feat/$slug-$n; continue; }
    [[ $rc -eq 2 ]] || fail "cannot read the branches of origin in $checkout"
    break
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

branch=feat/$slug
if local_has "$branch"; then
  # Branch -D only a stale branch: no worktree, no commit that no remote holds, no remote branch.
  keep=""
  git -C "$source" worktree list --porcelain | grep -xF "branch refs/heads/$branch" >/dev/null && keep=1
  [[ -z "$(git -C "$source" rev-list "$branch" --not --remotes)" ]] || keep=1
  remote_has "$branch" && keep=1
  # ls-remote exit 2 means no such branch. Any other failure leaves the answer unknown, so keep.
  rc=0
  git -C "$source" ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1 || rc=$?
  [[ $rc -eq 2 ]] || keep=1
  [[ -n "$keep" ]] || git -C "$source" branch -q -D "$branch" >&2
fi
# A name that a local branch or origin holds is taken.
if local_has "$branch" || remote_has "$branch"; then
  n=2
  while local_has "feat/$slug-$n" || remote_has "feat/$slug-$n"; do n=$((n + 1)); done
  branch=feat/$slug-$n
fi

git -C "$source" worktree add -q "$checkout" -b "$branch" origin/HEAD >&2 \
  || fail "git worktree add failed for $branch in $source"
echo "$repo $checkout $branch $source"
