#!/usr/bin/env bash
# Smoke test for target-worktree.sh against local bare origins and a stub gh.
#
# Usage: target-worktree-smoke.sh
# Output: one PASS/FAIL line per case. Exit 0 when every case passes, 1 otherwise.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$dir/target-worktree.sh
tmp=$(mktemp -d) && [ -n "$tmp" ] && tmp=$(cd "$tmp" && pwd -P) || { echo "ABORT: cannot create a temp directory" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

fails=0
eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }

mkdir "$tmp/bin"
cat > "$tmp/bin/gh" <<'G'
#!/usr/bin/env bash
echo "$*" >> "$STUB_LOG"
case "$1 $2" in
  "repo clone") git clone -q "$STUB_ORIGIN" "$4" ;;
  "repo view") echo main ;;
  *) exit 1 ;;
esac
G
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" STUB_LOG="$tmp/gh.log"

n=0
env_new() { # sets origin, src and sc for one case
  n=$((n+1))
  origin=$tmp/e$n/origin.git src=$tmp/e$n/src sc=$tmp/e$n/scratch
  export STUB_ORIGIN=$origin
  mkdir -p "$sc"
  git init -q --bare -b main "$origin"
  git init -q -b main "$tmp/e$n/seed"
  git -C "$tmp/e$n/seed" remote add origin "$origin"
  echo base > "$tmp/e$n/seed/f"
  git -C "$tmp/e$n/seed" add f && git -C "$tmp/e$n/seed" commit -qm base && git -C "$tmp/e$n/seed" push -q origin main
  git clone -q "$origin" "$src"
  : > "$STUB_LOG"
}
run() { out=$(bash "$script" "$@" 2>/dev/null) && rc=0 || rc=$?; }
commit_on() { git -C "$1" checkout -q "$2" && echo x >> "$1/f" && git -C "$1" commit -qam wip && git -C "$1" checkout -q main; }

env_new
run --scratch "$sc" o/r s "$src"
eq "free name: line" "$out" "o/r $sc/r feat/s $src"
eq "free name: worktree branch" "$(git -C "$sc/r" branch --show-current)" "feat/s"
eq "free name: starts at origin/HEAD" "$(git -C "$sc/r" rev-parse HEAD)" "$(git -C "$src" rev-parse origin/main)"

env_new
git -C "$src" worktree add -q "$tmp/live" -b feat/s origin/main
run --scratch "$sc" o/r s "$src"
eq "live worktree: falls back to -2" "$out" "o/r $sc/r feat/s-2 $src"
eq "live worktree: old worktree untouched" "$(git -C "$tmp/live" branch --show-current)" "feat/s"
git -C "$src" worktree remove --force "$tmp/live"

env_new
git -C "$src" branch --no-track feat/s origin/main && commit_on "$src" feat/s
before=$(git -C "$src" rev-parse feat/s)
run --scratch "$sc" o/r s "$src"
eq "unpushed commit: falls back to -2" "$out" "o/r $sc/r feat/s-2 $src"
eq "unpushed commit: branch and commit kept" "$(git -C "$src" rev-parse feat/s)" "$before"

env_new
git -C "$src" branch --no-track feat/s origin/main && commit_on "$src" feat/s
git -C "$src" tag feat/s origin/main
before=$(git -C "$src" rev-parse refs/heads/feat/s)
run --scratch "$sc" o/r s "$src"
eq "tag with the branch name: falls back to -2" "$out" "o/r $sc/r feat/s-2 $src"
eq "tag with the branch name: branch and commit kept" "$(git -C "$src" rev-parse refs/heads/feat/s 2>/dev/null)" "$before"

env_new
git -C "$src" branch --no-track feat/s origin/main && git -C "$src" push -q origin feat/s
run --scratch "$sc" o/r s "$src"
eq "pushed branch: falls back to -2" "$out" "o/r $sc/r feat/s-2 $src"
eq "pushed branch: local branch kept" "$(git -C "$src" show-ref --verify -q refs/heads/feat/s && echo yes)" "yes"

env_new
git -C "$src" branch --no-track feat/s origin/main
run --scratch "$sc" o/r s "$src"
eq "stale branch: reused" "$out" "o/r $sc/r feat/s $src"
eq "stale branch: recreated at origin/HEAD" "$(git -C "$sc/r" rev-parse HEAD)" "$(git -C "$src" rev-parse origin/main)"

env_new
git -C "$src" branch --no-track feat/s origin/main && commit_on "$src" feat/s
git -C "$src" branch --no-track feat/s-2 origin/main && commit_on "$src" feat/s-2
run --scratch "$sc" o/r s "$src"
eq "taken -2: falls back to -3" "$out" "o/r $sc/r feat/s-3 $src"

env_new
git -C "$src" remote set-head origin -d >/dev/null
run --scratch "$sc" o/r s "$src"
eq "no origin/HEAD: set-head -a restores it" "$out" "o/r $sc/r feat/s $src"
eq "no origin/HEAD: gh not called" "$(cat "$STUB_LOG")" ""

env_new
git -C "$src" remote set-head origin -d >/dev/null
git -C "$origin" symbolic-ref HEAD refs/heads/missing
run --scratch "$sc" o/r s "$src"
eq "bare HEAD missing: gh fallback succeeds" "$out" "o/r $sc/r feat/s $src"
eq "bare HEAD missing: gh repo view called" "$(cat "$STUB_LOG")" "repo view o/r --json defaultBranchRef -q .defaultBranchRef.name"

env_new
run --scratch "$sc" o/r s
eq "no source: three-field line" "$out" "o/r $sc/r feat/s"
eq "no source: branch checked out" "$(git -C "$sc/r" branch --show-current)" "feat/s"

env_new
mkdir "$sc/r"
run --scratch "$sc" o/r s "$src"
eq "existing checkout path: exit 1" "$rc" "1"
eq "existing checkout path: empty stdout" "$out" ""

env_new
run o/r s "$src"
eq "missing --scratch: exit 1" "$rc" "1"
eq "missing --scratch: empty stdout" "$out" ""

env_new
mkdir "$tmp/sp ace"
run --scratch "$tmp/sp ace" o/r s "$src"
eq "whitespace in scratch: exit 1" "$rc" "1"
eq "whitespace in scratch: empty stdout" "$out" ""
cp -R "$src" "$tmp/sp src"
run --scratch "$sc" o/r s "$tmp/sp src"
eq "whitespace in source: exit 1" "$rc" "1"
eq "whitespace in source: nothing created" "$(ls "$sc")" ""

env_new
git -C "$src" branch --no-track feat/s origin/main
mkdir "$tmp/gbin"
cat > "$tmp/gbin/git" <<G
#!/usr/bin/env bash
for a in "\$@"; do [ "\$a" = ls-remote ] && exit 128; done
exec "$(command -v git)" "\$@"
G
chmod +x "$tmp/gbin/git"
path_saved=$PATH
PATH="$tmp/gbin:$PATH"
run --scratch "$sc" o/r s "$src"
PATH=$path_saved
eq "unreachable origin: falls back to -2" "$out" "o/r $sc/r feat/s-2 $src"
eq "unreachable origin: local branch kept" "$(git -C "$src" show-ref --verify -q refs/heads/feat/s && echo yes)" "yes"

env_new
git -C "$src" push -q origin origin/main:refs/heads/feat/s
run --scratch "$sc" o/r s "$src"
eq "name on origin, no local branch: falls back to -2" "$out" "o/r $sc/r feat/s-2 $src"

env_new
git -C "$src" push -q origin origin/main:refs/heads/feat/s origin/main:refs/heads/feat/s-2
run --scratch "$sc" o/r s "$src"
eq "-2 on origin: falls back to -3" "$out" "o/r $sc/r feat/s-3 $src"

env_new
git -C "$src" push -q origin origin/main:refs/heads/feat/s origin/main:refs/heads/feat/s-2
run --scratch "$sc" o/r s
eq "no source, names on origin: line uses -3" "$out" "o/r $sc/r feat/s-3"
eq "no source, names on origin: branch checked out" "$(git -C "$sc/r" branch --show-current)" "feat/s-3"

env_new
git -C "$src" branch --no-track feat/s origin/main
mkdir "$tmp/rbin"
cat > "$tmp/rbin/git" <<G
#!/usr/bin/env bash
for a in "\$@"; do [ "\$a" = rev-list ] && exit 128; done
exec "$(command -v git)" "\$@"
G
chmod +x "$tmp/rbin/git"
path_saved=$PATH
PATH="$tmp/rbin:$PATH"
run --scratch "$sc" o/r s "$src"
PATH=$path_saved
eq "rev-list fails: falls back to -2" "$out" "o/r $sc/r feat/s-2 $src"
eq "rev-list fails: local branch kept" "$(git -C "$src" show-ref --verify -q refs/heads/feat/s && echo yes)" "yes"

# --reuse: continue in an existing checkout. Nothing is created, and the output line has the same format.
env_new
run --scratch "$sc" o/r s "$src"
first=$out
echo round1 >> "$sc/r/f" && git -C "$sc/r" commit -qam round1
before=$(git -C "$sc/r" rev-parse HEAD)
run --reuse "$sc/r" o/r "$src"
eq "reuse: line names the recorded checkout and branch" "$out" "o/r $sc/r feat/s $src"
eq "reuse: same line as the first call" "$out" "$first"
eq "reuse: no second checkout, no new branch" "$(ls "$sc") $(git -C "$src" branch --list 'feat/s*' | tr -d ' *+' | paste -sd, -)" "r feat/s"
eq "reuse: commits of the first round stay" "$(git -C "$sc/r" rev-parse HEAD)" "$before"
run --reuse "$sc/r" o/r
eq "reuse without a source: three-field line" "$out" "o/r $sc/r feat/s"
run --reuse "$sc/missing" o/r "$src"
eq "reuse: missing path -> exit 1, empty stdout" "$rc $out" "1 "
mkdir "$sc/plain"
run --reuse "$sc/plain" o/r "$src"
eq "reuse: not a git checkout -> exit 1" "$rc $out" "1 "
git -C "$sc/r" checkout -q --detach
run --reuse "$sc/r" o/r "$src"
eq "reuse: detached HEAD -> exit 1" "$rc $out" "1 "
git -C "$sc/r" checkout -q feat/s
mkdir -p "$sc/r/sub"
run --reuse "$sc/r/sub" o/r "$src"
eq "reuse: a subdirectory is not the checkout -> exit 1" "$rc $out" "1 "
mkdir "$tmp/re use"
git -C "$src" worktree add -q "$tmp/re use/r" -b feat/ws origin/main
run --reuse "$tmp/re use/r" o/r "$src"
eq "reuse: whitespace in the path -> exit 1" "$rc $out" "1 "

[ "$fails" -eq 0 ] || { echo "$fails case(s) failed"; exit 1; }
