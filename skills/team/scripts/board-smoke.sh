#!/usr/bin/env bash
# Smoke cases for board.sh against a throwaway repo.
set -euo pipefail

BOARD="$(cd "$(dirname "$0")" && pwd)/board.sh"
tmp=$(mktemp -d)
trap 'chmod -R u+rwx "$tmp/unreadable" 2>/dev/null || true; rm -rf "$tmp"' EXIT  # the unreadable-parent case must not block cleanup
export GIT_AUTHOR_NAME=smoke GIT_AUTHOR_EMAIL=smoke@example.com
export GIT_COMMITTER_NAME=smoke GIT_COMMITTER_EMAIL=smoke@example.com
export BF_TEAM_DASHBOARD=off

pass=0
check() {
  if python3 -c "import json,os,sys; d=json.load(sys.stdin); sys.exit(0 if ($2) else 1)" <<<"$3"; then
    pass=$((pass + 1))
  else
    echo "FAIL: $1"; echo "  got: $3"; exit 1
  fi
}

repo="$tmp/repo with space (x)"
mkdir -p "$repo"
cd "$repo"
git init -q -b main
printf 'a\n' > a.txt
printf 'b\n' > b.txt
git add . && git commit -qm init

out=$(bash "$BOARD" status || true)
check "no_run names the directory it looked in" "d['error']=='no_run' and '/repo with space (x)/.bf/team' in d['detail']" "$out"

printf '%s\n' "#123 don't \"break\" \$(echo pwned) here" 'PY' 'EOF' > "$tmp/idea.txt"
out=$(bash "$BOARD" init --slug add-login < "$tmp/idea.txt")
check "init creates feature branch" "d['feature_branch']=='feat/add-login' and d['created_branch'] and not d['resumed']" "$out"
[ "$(git branch --show-current)" = "feat/add-login" ] || { echo "FAIL: not on feature branch"; exit 1; }
out=$(python3 -c "import json;print(json.dumps(json.load(open('$repo/.bf/team/add-login/board.json'))))")
check "idea kept verbatim" "d['idea']==open('$tmp/idea.txt').read().rstrip('\n')" "$out"

out=$(bash "$BOARD" init --slug add-login < /dev/null)
check "init resumes" "d['resumed'] and not d['created_branch']" "$out"

git checkout -q -b side && printf 's\n' > s.txt && git add s.txt && git commit -qm side
out=$(bash "$BOARD" init --slug other < /dev/null)
check "off default branch asks for a choice" "d['needs_branch_choice'] and d['current_branch']=='side'" "$out"
[ ! -d .bf/team/other ] || { echo "FAIL: run created before the branch choice"; exit 1; }
printf 'dirty\n' >> a.txt
out=$(bash "$BOARD" init --slug other --branch new < /dev/null || true)
check "dirty tree refused before a switch" "d['error']=='dirty_tree' and 'a.txt' in d['detail']" "$out"
[ ! -d .bf/team/other ] || { echo "FAIL: run created on a dirty refusal"; exit 1; }
git checkout -q -- a.txt
out=$(bash "$BOARD" init --slug other --branch new < /dev/null)
check "--branch new cuts from default" "d['feature_branch']=='feat/other' and d['created_branch']" "$out"
[ ! -f s.txt ] || { echo "FAIL: feat/other carries the side branch commit"; exit 1; }
git checkout -q side
out=$(bash "$BOARD" init --slug third --branch current < /dev/null)
check "--branch current adopts the branch" "d['feature_branch']=='side' and not d['created_branch']" "$out"
git checkout -q feat/add-login
bash "$BOARD" init --slug add-login < /dev/null >/dev/null

out=$(bash "$BOARD" init --slug 'Bad Slug' < /dev/null || true)
check "bad slug rejected" "d['error']=='bad_slug'" "$out"

bash "$BOARD" add t1 --title "Edit a" --mode micro >/dev/null
bash "$BOARD" add t2 --title "Edit b" --mode quick --model opus >/dev/null
bash "$BOARD" add t3 --title "Both" --mode micro --deps t1,t2 >/dev/null
bash "$BOARD" add r1 --title "Look around" --mode research >/dev/null
out=$(bash "$BOARD" add t1 --title dup --mode micro || true)
check "duplicate id rejected" "d['error']=='duplicate_task'" "$out"
out=$(bash "$BOARD" add t9 --title x --mode micro --deps nope || true)
check "unknown dep rejected" "d['error']=='unknown_task'" "$out"

out=$(bash "$BOARD" ready)
check "ready skips blocked task" "sorted(t['id'] for t in d['ready'])==['r1','t1','t2']" "$out"

out=$(bash "$BOARD" branch r1 || true)
check "research gets no branch" "d['error']=='mode_has_no_branch'" "$out"

out=$(bash "$BOARD" branch t1)
check "task branch made" "d['branch']=='team/add-login/t1' and d['base']=='feat/add-login'" "$out"
out=$(bash "$BOARD" branch t1)
check "branch is idempotent" "d['branch']=='team/add-login/t1'" "$out"
bash "$BOARD" branch t2 >/dev/null

# The harness gives each developer a locked worktree on its own branch; the developer checks out the task branch.
wt1="$tmp/wt one"; wt2="$tmp/wt two"
git worktree add -q --lock -b worktree-agent-1 "$wt1" feat/add-login
git worktree add -q --lock -b worktree-agent-2 "$wt2" feat/add-login
git -C "$wt1" checkout -q team/add-login/t1
git -C "$wt2" checkout -q team/add-login/t2
printf 'a1\n' > "$wt1/a.txt" && git -C "$wt1" commit -qam "t1"
mkdir -p "$wt1/.bf/sessions" && printf 'log\n' > "$wt1/.bf/sessions/x.md"
printf 'a2\n' > "$wt2/a.txt" && git -C "$wt2" commit -qam "t2"
bash "$BOARD" set t1 "worktree=$wt1" >/dev/null
bash "$BOARD" set t2 "worktree=$wt2" >/dev/null

out=$(bash "$BOARD" diff t1)
check "diff writes the whole task diff and its length" "d['path'].endswith('/reports/t1.diff') and d['files']==['a.txt'] and '+a1' in open(d['path']).read() and d['lines']==len(open(d['path']).read().splitlines())" "$out"
out=$(bash "$BOARD" diff r1 || true)
check "diff needs a task branch" "d['error']=='no_branch'" "$out"

out=$(bash "$BOARD" set t1 status=review rework=+1 assignee=dev-t1)
check "set updates fields" "d['task']['status']=='review' and d['task']['rework']==1" "$out"
out=$(bash "$BOARD" set t1 status=bogus || true)
check "bad status rejected" "d['error']=='bad_status'" "$out"

out=$(bash "$BOARD" merge t1)
check "merge succeeds" "d['merged'] and d['worktree_kept']==''" "$out"
[ ! -d "$wt1" ] || { echo "FAIL: locked worktree left behind"; exit 1; }
! git rev-parse --verify --quiet refs/heads/team/add-login/t1 >/dev/null || { echo "FAIL: merged branch left behind"; exit 1; }

out=$(bash "$BOARD" merge t2)
check "conflict reported, not raised" "not d['merged'] and d['conflict'] and 'a.txt' in d['files']" "$out"
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "FAIL: merge not aborted"; exit 1; }

printf 'stray\n' > "$wt2/stray.txt"
bash "$BOARD" set t2 status=dropped >/dev/null
out=$(bash "$BOARD" cleanup)
check "stray file keeps the worktree" "d['kept']==['$wt2']" "$out"
rm "$wt2/stray.txt"
bash "$BOARD" set t2 status=todo >/dev/null

out=$(cd "$wt2" && bash "$BOARD" status)
check "status works from inside a worktree" "d['counts']['done']==1" "$out"

bash "$BOARD" set t2 status=dropped >/dev/null
out=$(bash "$BOARD" ready)
check "done and dropped deps unblock" "'t3' in [t['id'] for t in d['ready']]" "$out"

out=$(bash "$BOARD" cleanup)
check "cleanup removes dropped worktree" "len(d['removed'])==1 and d['kept']==[]" "$out"
! git rev-parse --verify --quiet refs/heads/team/add-login/t1 >/dev/null || { echo "FAIL: cleanup left a merged branch"; exit 1; }

out=$(bash "$BOARD" status)
check "status names the kind" "d['kind']=='feature'" "$out"
out=$(bash "$BOARD" init --slug add-login --kind poc < /dev/null || true)
check "resume with another kind refused" "d['error']=='kind_mismatch'" "$out"

# A task with no recorded worktree: merge finds the harness worktree from its branch.
# Its only leftovers are .bf/ and an ignored __pycache__/, so --force removes it.
printf '__pycache__/\n' >> "$(git rev-parse --git-common-dir)/info/exclude"
bash "$BOARD" add t4 --title "Edit c" --mode micro >/dev/null
bash "$BOARD" branch t4 >/dev/null
wt4="$tmp/wt four"
git worktree add -q --lock -b worktree-agent-4 "$wt4" feat/add-login
git -C "$wt4" checkout -q team/add-login/t4
printf 'c\n' > "$wt4/b.txt" && git -C "$wt4" commit -qam "t4"
mkdir -p "$wt4/.bf/sessions" "$wt4/pkg/__pycache__" && printf 'log\n' > "$wt4/.bf/sessions/x.md" && printf 'pyc\n' > "$wt4/pkg/__pycache__/m.pyc"
out=$(bash "$BOARD" merge t4)
check "merge finds the worktree from the branch" "d['merged'] and d['worktree_kept']==''" "$out"
[ ! -d "$wt4" ] || { echo "FAIL: unrecorded worktree left behind"; exit 1; }
! git rev-parse --verify --quiet refs/heads/team/add-login/t4 >/dev/null || { echo "FAIL: unrecorded task branch left behind"; exit 1; }

# A stray file that is not ignored keeps the worktree, and the board records it so cleanup retries.
bash "$BOARD" add t5 --title "Edit d" --mode micro >/dev/null
bash "$BOARD" branch t5 >/dev/null
wt5="$tmp/wt five"
git worktree add -q --lock -b worktree-agent-5 "$wt5" feat/add-login
git -C "$wt5" checkout -q team/add-login/t5
printf 'd\n' > "$wt5/d.txt" && git -C "$wt5" add d.txt && git -C "$wt5" commit -qm "t5"
printf 'stray\n' > "$wt5/stray.txt"
out=$(bash "$BOARD" merge t5)
check "a stray file keeps the worktree" "d['merged'] and d['worktree_kept'].endswith('wt five')" "$out"
[ -d "$wt5" ] || { echo "FAIL: stray-file worktree removed"; exit 1; }
out=$(bash "$BOARD" cleanup)
check "cleanup retries a kept worktree" "[w for w in d['kept'] if w.endswith('wt five')] and not d['removed']" "$out"
rm "$wt5/stray.txt"
out=$(bash "$BOARD" cleanup)
check "cleanup removes it once the stray file is gone" "[w for w in d['removed'] if w.endswith('wt five')]" "$out"
[ ! -d "$wt5" ] || { echo "FAIL: kept worktree not removed on retry"; exit 1; }

# The harness puts a worktree under .claude/worktrees/agent-<x> on branch worktree-agent-<x>. A merge that removes
# the worktree deletes that branch too. A worktree it keeps keeps its branch.
printf '.claude/\n' >> "$(git rev-parse --git-common-dir)/info/exclude"
for n in 6 7; do
  bash "$BOARD" add "t$n" --title "Harness $n" --mode micro >/dev/null
  bash "$BOARD" branch "t$n" >/dev/null
  hw="$repo/.claude/worktrees/agent-h$n"
  git worktree add -q --lock -b "worktree-agent-h$n" "$hw" feat/add-login
  git -C "$hw" checkout -q "team/add-login/t$n"
  printf 'h%s\n' "$n" > "$hw/h$n.txt" && git -C "$hw" add "h$n.txt" && git -C "$hw" commit -qm "t$n"
done
out=$(bash "$BOARD" merge t6)
check "merge deletes the harness branch" "d['merged'] and d['harness_deleted']==['worktree-agent-h6'] and d['harness_kept']==[]" "$out"
[ ! -d "$repo/.claude/worktrees/agent-h6" ] || { echo "FAIL: harness worktree left behind"; exit 1; }
! git rev-parse --verify --quiet refs/heads/worktree-agent-h6 >/dev/null || { echo "FAIL: harness branch left behind"; exit 1; }
printf 'stray\n' > "$repo/.claude/worktrees/agent-h7/stray.txt"
out=$(bash "$BOARD" merge t7)
check "a kept worktree keeps its harness branch" "d['merged'] and d['worktree_kept'] and d['harness_deleted']==[] and d['harness_kept']==[]" "$out"
git rev-parse --verify --quiet refs/heads/worktree-agent-h7 >/dev/null || { echo "FAIL: kept worktree lost its harness branch"; exit 1; }
rm "$repo/.claude/worktrees/agent-h7/stray.txt"
out=$(bash "$BOARD" cleanup)
check "cleanup deletes the harness branch" "d['harness_deleted']==['worktree-agent-h7'] and d['harness_kept']==[]" "$out"
! git rev-parse --verify --quiet refs/heads/worktree-agent-h7 >/dev/null || { echo "FAIL: cleanup left the harness branch"; exit 1; }
# A harness branch with a commit that the feature branch lacks: branch -d refuses, the branch stays and is reported.
bash "$BOARD" add t8 --title "Harness 8" --mode micro >/dev/null
bash "$BOARD" branch t8 >/dev/null
hw="$repo/.claude/worktrees/agent-h8"
git worktree add -q --lock -b worktree-agent-h8 "$hw" feat/add-login
printf 'extra\n' > "$hw/extra.txt" && git -C "$hw" add extra.txt && git -C "$hw" commit -qm "unmerged harness work"
git -C "$hw" checkout -q team/add-login/t8
printf 'h8\n' > "$hw/h8.txt" && git -C "$hw" add h8.txt && git -C "$hw" commit -qm t8
out=$(bash "$BOARD" merge t8)
check "merge reports a harness branch that branch -d refuses" "d['merged'] and d['harness_deleted']==[] and len(d['harness_kept'])==1 and d['harness_kept'][0]['branch']=='worktree-agent-h8' and d['harness_kept'][0]['detail']!=''" "$out"
git rev-parse --verify --quiet refs/heads/worktree-agent-h8 >/dev/null || { echo "FAIL: a refused harness branch was deleted"; exit 1; }

other="$tmp/other repo"
mkdir -p "$other" && ( cd "$other" && git init -q -b main && printf 'o\n' > o.txt && git add . && git commit -qm init )
out=$(bash "$BOARD" repo api --path "$other")
check "repo registered with a lead worktree" "d['created'] and d['feature_branch']=='feat/add-login' and d['worktree'].endswith('/repos/api')" "$out"
lead_wt=$(python3 -c "import json,sys;print(json.load(sys.stdin)['worktree'])" <<<"$out")
out=$(bash "$BOARD" repo api --path "$other")
check "repo is idempotent" "not d['created']" "$out"
out=$(bash "$BOARD" repo self --path "$repo" || true)
check "session repo refused as other repo" "d['error']=='session_repo'" "$out"
out=$(bash "$BOARD" add x1 --title "Big api change" --mode quick --repo api || true)
check "quick refused in another repo" "d['error']=='mode_not_for_other_repo'" "$out"
out=$(bash "$BOARD" add x2 --title "Api tweak" --mode micro --repo nope || true)
check "unknown repo refused" "d['error']=='unknown_repo'" "$out"
bash "$BOARD" add x2 --title "Api tweak" --mode micro --repo api >/dev/null
bash "$BOARD" add x3 --title "Api tweak two" --mode micro --repo api >/dev/null
out=$(bash "$BOARD" ready)
check "one other-repo micro task at a time" "'x2' in [t['id'] for t in d['ready']] and d['held']==['x3']" "$out"
bash "$BOARD" set x3 status=dropped >/dev/null
out=$(bash "$BOARD" branch x2 || true)
check "other-repo task gets no team branch" "d['error']=='other_repo_task'" "$out"

# micro's target-worktree.sh makes a checkout on its own branch; the developer rebases it on the repo's team branch.
chk="$tmp/micro checkout"
git -C "$other" worktree add -q -b feat/api-tweak "$chk" feat/add-login
printf 'o2\n' > "$chk/o.txt" && git -C "$chk" commit -qam "api tweak"
mkdir -p "$chk/.bf/sessions" && printf 'log\n' > "$chk/.bf/sessions/x.md"
bash "$BOARD" set x2 branch=feat/api-tweak "worktree=$chk" >/dev/null
out=$(bash "$BOARD" merge x2)
check "other-repo task merges into its lead worktree" "d['merged'] and d['repo']=='api' and d['worktree_kept']==''" "$out"
[ "$(cat "$lead_wt/o.txt")" = "o2" ] || { echo "FAIL: lead worktree lacks the merge"; exit 1; }
[ "$(git branch --show-current)" = "feat/add-login" ] && [ ! -f o.txt ] || { echo "FAIL: session checkout touched"; exit 1; }
! git -C "$other" rev-parse --verify --quiet refs/heads/feat/api-tweak >/dev/null || { echo "FAIL: merged other-repo branch left"; exit 1; }
out=$(bash "$BOARD" status)
check "status lists repos and task repo" "'api' in d['repos'] and [t['repo'] for t in d['tasks'] if t['id']=='x2']==['api']" "$out"
bash "$BOARD" set t3 status=dropped >/dev/null
bash "$BOARD" set r1 status=dropped >/dev/null
out=$(bash "$BOARD" cleanup)
check "cleanup removes the lead worktree once all tasks finish" "'$lead_wt' in d['removed']" "$out"
git -C "$other" rev-parse --verify --quiet refs/heads/feat/add-login >/dev/null || { echo "FAIL: cleanup lost the repo team branch"; exit 1; }
pass=$((pass + 1))

# The lead worktree is gone after that cleanup. A later cleanup still works from the repo's own checkout.
[ ! -d "$lead_wt" ] || { echo "FAIL: lead worktree still there"; exit 1; }
bash "$BOARD" add x4 --title "Api late" --mode micro --repo api >/dev/null
git -C "$other" branch feat/api-late main
late="$tmp/late checkout"
git -C "$other" worktree add -q "$late" feat/api-late
bash "$BOARD" set x4 branch=feat/api-late "worktree=$late" status=done >/dev/null
out=$(bash "$BOARD" cleanup 2>&1 || true)
check "cleanup survives a gone lead worktree and cleans the rest" "'$late' in d['removed']" "$out"
[ ! -d "$late" ] || { echo "FAIL: cleanup left the done task worktree"; exit 1; }
! git -C "$other" rev-parse --verify --quiet refs/heads/feat/api-late >/dev/null || { echo "FAIL: cleanup left the merged branch"; exit 1; }

# A recorded worktree that is the main checkout is skipped.
bash "$BOARD" add m1 --title "Main" --mode micro >/dev/null
bash "$BOARD" set m1 "worktree=$repo" status=done >/dev/null
out=$(bash "$BOARD" cleanup)
check "cleanup skips the main checkout" "d['removed']==[] and d['kept']==[]" "$out"
[ -d "$repo/.git" ] || { echo "FAIL: cleanup removed the main checkout"; exit 1; }

# Merge treats it the same way: nothing to remove, the merged branch goes, the checkout stays.
bash "$BOARD" add m2 --title "Main merge" --mode micro >/dev/null
bash "$BOARD" branch m2 >/dev/null
git checkout -q team/add-login/m2
printf 'm2\n' > m2.txt && git add m2.txt && git commit -qm m2
git checkout -q feat/add-login
bash "$BOARD" set m2 "worktree=$repo" >/dev/null
out=$(bash "$BOARD" merge m2)
check "merge with the main checkout recorded keeps nothing" "d['merged'] and d['worktree_kept']==''" "$out"
[ -d "$repo/.git" ] || { echo "FAIL: merge removed the main checkout"; exit 1; }
! git rev-parse --verify --quiet refs/heads/team/add-login/m2 >/dev/null || { echo "FAIL: merge left the merged branch"; exit 1; }

nogit="$tmp/no git home"
mkdir -p "$nogit/work"
out=$(cd "$nogit/work" && HOME="$nogit" bash "$BOARD" init --slug proof --kind poc < "$tmp/idea.txt")
check "poc runs outside a repo" "d['kind']=='poc' and d['run_dir']=='$nogit/.bf/team/proof'" "$out"
out=$(cd "$nogit/work" && HOME="$nogit" bash "$BOARD" add c1 --title "Parser" --mode poc)
check "poc task added" "d['added']=='c1'" "$out"
out=$(cd "$nogit/work" && HOME="$nogit" bash "$BOARD" branch c1 || true)
check "poc has no branches" "d['error']=='poc_has_no_git'" "$out"
out=$(cd "$nogit/work" && HOME="$nogit" bash "$BOARD" init --slug proof < /dev/null)
check "poc resumes without --kind" "d['kind']=='poc' and d['resumed']" "$out"
out=$(cd "$nogit/work" && HOME="$nogit" bash "$BOARD" init --slug feat-x < /dev/null || true)
check "feature run needs a repo" "d['error']=='not_a_git_repo'" "$out"

out=$(bash "$BOARD" init --slug inrepo-poc --kind poc < /dev/null)
check "poc in a repo leaves the branch alone" "d['kind']=='poc' and 'feature_branch' not in d" "$out"
[ "$(git branch --show-current)" = "feat/add-login" ] || { echo "FAIL: poc init switched branches"; exit 1; }

git checkout -q main
up="$tmp/upstream.git"; git clone -q --bare "$repo" "$up"
git remote add origin "$up" && git fetch -q origin
other="$tmp/other clone"; git clone -q "$up" "$other"
printf 'r\n' > "$other/remote.txt" && git -C "$other" add remote.txt && git -C "$other" commit -qm remote && git -C "$other" push -q origin main
git fetch -q origin
out=$(bash "$BOARD" init --slug from-remote --branch new < /dev/null)
check "--branch new on default branch made" "d['feature_branch']=='feat/from-remote'" "$out"
[ -f remote.txt ] || { echo "FAIL: feat/from-remote cut from stale local main"; exit 1; }
pass=$((pass + 1))

# A new branch cut from origin/main never tracks it. Tracking writes .git/config, which a sandbox can block.
cfg_before=$(cat "$(git rev-parse --git-dir)/config")
out=$(bash "$BOARD" init --slug no-track --branch new < /dev/null)
check "init made the no-track branch from origin/main" "d['feature_branch']=='feat/no-track' and d['created_branch']" "$out"
[ "$(cat "$(git rev-parse --git-dir)/config")" = "$cfg_before" ] || { echo "FAIL: init changed .git/config"; exit 1; }
git rev-parse --abbrev-ref "feat/no-track@{upstream}" >/dev/null 2>&1 && { echo "FAIL: feat/no-track tracks an upstream"; exit 1; }
tgt="$tmp/no-track target"; git clone -q "$up" "$tgt"
tgt_cfg_before=$(cat "$tgt/.git/config")
out=$(bash "$BOARD" repo notrack --path "$tgt")
check "repo worktree made from origin/main" "d['created']" "$out"
[ "$(cat "$tgt/.git/config")" = "$tgt_cfg_before" ] || { echo "FAIL: repo changed the other repo's .git/config"; exit 1; }
git -C "$tgt" rev-parse --abbrev-ref "feat/no-track@{upstream}" >/dev/null 2>&1 && { echo "FAIL: repo branch tracks an upstream"; exit 1; }
pass=$((pass + 1))

# Without origin/HEAD, board.sh (init and repo) and landscape.sh agree on the default branch.
LANDSCAPE="$(dirname "$BOARD")/landscape.sh"
for name in main master; do
  sess="$tmp/session-$name"; tgt="$tmp/target-$name"
  for r in "$sess" "$tgt"; do
    mkdir -p "$r" && ( cd "$r" && git init -q -b "$name" && printf 'x\n' > x.txt && git add . && git commit -qm init )
  done
  out=$(cd "$sess" && bash "$BOARD" init --slug nohead < /dev/null)
  check "init default branch without origin/HEAD ($name)" "d['default_branch']=='$name'" "$out"
  out=$(cd "$sess" && bash "$BOARD" repo tgt --path "$tgt")
  check "repo base without origin/HEAD ($name)" "d['created']" "$out"
  [ "$(git -C "$tgt" rev-parse feat/nohead)" = "$(git -C "$tgt" rev-parse "$name")" ] || { echo "FAIL: repo not cut from $name"; exit 1; }
  out=$(printf '%s\n' "$tgt" | bash "$LANDSCAPE")
  check "landscape agrees with board ($name)" "d['repos'][0]['default_branch']=='$name'" "$out"
done
pass=$((pass + 1))

# A repo with no origin/HEAD, main or master has an unknown default branch.
sess="$tmp/session-trunk"; tgt="$tmp/target-trunk"
for r in "$sess" "$tgt"; do
  mkdir -p "$r" && ( cd "$r" && git init -q -b trunk && printf 'x\n' > x.txt && git add . && git commit -qm init )
done
out=$(cd "$sess" && bash "$BOARD" init --slug nohead < /dev/null)
check "init asks for a choice when the default branch is unknown" "d['needs_branch_choice'] and d['current_branch']=='trunk' and d['default_branch']==''" "$out"
(cd "$sess" && bash "$BOARD" init --slug nohead --branch current < /dev/null >/dev/null)
out=$(cd "$sess" && bash "$BOARD" repo tgt --path "$tgt" || true)
check "repo refuses an unknown default branch" "d['error']=='no_default_branch'" "$out"
git -C "$tgt" rev-parse --verify -q feat/nohead >/dev/null && { echo "FAIL: branch made despite no_default_branch"; exit 1; }
out=$(printf '%s\n' "$tgt" | bash "$LANDSCAPE")
check "landscape reports an unknown default branch as empty" "d['repos'][0]['default_branch']==''" "$out"
pass=$((pass + 1))

# The event log: one line per state change, none for reads or failures. Agent names stay within 64 characters.
ev="$tmp/events"
mkdir -p "$ev" && ( cd "$ev" && git init -q -b main && printf 'x\n' > x.txt && git add . && git commit -qm init )
long="a-very-long-slug-that-goes-on-and-on-and-on-abcd"
(cd "$ev" && bash "$BOARD" init --slug "$long" < /dev/null >/dev/null)
out=$(cd "$ev" && bash "$BOARD" add t1 --title "Edit" --mode micro)
check "add prints a capped agent name" "len(d['agent'])<=64 and d['agent'].endswith('-t1') and d['agent'].startswith('dev-')" "$out"
out=$(cd "$ev" && bash "$BOARD" add research-with-a-long-task-id --title "Look" --mode research)
check "research agent name keeps the id whole" "len(d['agent'])==64 and d['agent'].startswith('research-') and d['agent'].endswith('-research-with-a-long-task-id')" "$out"
out=$(cd "$ev" && bash "$BOARD" status)
check "status shows agent" "all(t['agent'] for t in d['tasks'])" "$out"
log="$ev/.bf/team/$long/events.jsonl"
lines_before=$(wc -l < "$log")
(cd "$ev" && bash "$BOARD" status >/dev/null && bash "$BOARD" ready >/dev/null && bash "$BOARD" paths >/dev/null)
(cd "$ev" && bash "$BOARD" set t1 status=bogus >/dev/null || true)
(cd "$ev" && bash "$BOARD" add t1 --title dup --mode micro >/dev/null || true)
[ "$(wc -l < "$log")" = "$lines_before" ] || { echo "FAIL: read-only or failed command wrote an event"; exit 1; }
(cd "$ev" && bash "$BOARD" set t1 status=in_progress rework=+1 >/dev/null)
(cd "$ev" && bash "$BOARD" branch t1 >/dev/null)
git -C "$ev" worktree add -q "$tmp/ev-wt" "team/$long/t1"
( cd "$tmp/ev-wt" && printf 'w\n' > w.txt && git add w.txt && git commit -qm work )
(cd "$ev" && bash "$BOARD" set t1 worktree="$tmp/ev-wt" >/dev/null)
out=$(cd "$ev" && bash "$BOARD" merge t1)
check "merge succeeded" "d['merged']" "$out"
out=$(python3 -c "
import json
print(json.dumps([json.loads(l) for l in open('$log')]))")
check "event lines and fields" "all(set(r)=={'ts','cmd','id','changes','result'} and r['ts'].endswith('Z') for r in d) and [r['cmd'] for r in d]==['init','add','add','set','branch','set','merge'] and d[0]['changes']=={'resumed':False,'kind':'feature'} and d[1]['changes']['id']=='t1' and d[3]['changes']=={'status':['todo','in_progress'],'rework':[0,1]} and d[4]['changes']['branch'][0]=='' and d[6]['changes']=={'status':['in_progress','done']} and d[6]['result']['merged'] is True and d[0]['id'] is None and d[0]['result'] is None" "$out"
pass=$((pass + 1))

# One call that names a key twice logs the value from before the call as the old value.
(cd "$ev" && bash "$BOARD" add t9 --title "Twice" --mode micro >/dev/null)
(cd "$ev" && bash "$BOARD" set t9 status=in_progress status=review rework=+1 rework=+1 >/dev/null)
out=$(tail -n 1 "$log" | python3 -c "import json,sys;print(json.dumps(json.load(sys.stdin)))")
check "repeated key keeps the first old value" "d['cmd']=='set' and d['changes']=={'status':['todo','review'],'rework':[0,2]}" "$out"

# repo and cleanup log. A repeated repo call does not log. A poc init logs from its own call site.
ev_other="$tmp/ev-other"
mkdir -p "$ev_other" && ( cd "$ev_other" && git init -q -b main && printf 'o\n' > o.txt && git add . && git commit -qm init )
(cd "$ev" && bash "$BOARD" repo evapi --path "$ev_other" >/dev/null)
out=$(tail -n 1 "$log" | python3 -c "import json,sys;print(json.dumps(json.load(sys.stdin)))")
check "repo logs when it creates" "d['cmd']=='repo' and d['result']['created'] is True" "$out"
lines_before=$(wc -l < "$log")
(cd "$ev" && bash "$BOARD" repo evapi --path "$ev_other" >/dev/null)
[ "$(wc -l < "$log")" = "$lines_before" ] || { echo "FAIL: repo that created nothing wrote an event"; exit 1; }
(cd "$ev" && bash "$BOARD" cleanup >/dev/null)
out=$(tail -n 1 "$log" | python3 -c "import json,sys;print(json.dumps(json.load(sys.stdin)))")
check "cleanup logs removed and kept" "d['cmd']=='cleanup' and 'removed' in d['result'] and 'kept' in d['result']" "$out"
(cd "$ev" && bash "$BOARD" init --slug evpoc --kind poc < /dev/null >/dev/null)
out=$(python3 -c "
import json
print(json.dumps(json.loads(open('$ev/.bf/team/evpoc/events.jsonl').readline())))")
check "poc init logs" "d['cmd']=='init' and d['changes']=={'resumed':False,'kind':'poc'}" "$out"

(cd "$ev" && bash "$BOARD" init --slug "$long" < /dev/null >/dev/null)

# An old board has no agent key on its tasks. status still prints and shows an empty agent.
python3 - "$log" <<'PY'
import json, sys, os
bp = os.path.join(os.path.dirname(sys.argv[1]), 'board.json')
b = json.load(open(bp))
del b['tasks'][0]['agent']
json.dump(b, open(bp, 'w'))
PY
out=$(cd "$ev" && bash "$BOARD" status)
check "status copes with a task that has no agent" "d['tasks'][0]['agent']==''" "$out"
pass=$((pass + 1))

# status shows the live worktree and build-state phase of a running task, and nothing for the others.
lv="$tmp/live"
mkdir -p "$lv" && ( cd "$lv" && git init -q -b main && printf 'x\n' > x.txt && git add . && git commit -qm init )
(cd "$lv" && bash "$BOARD" init --slug live < /dev/null >/dev/null)
for n in 1 2 3 4; do (cd "$lv" && bash "$BOARD" add "t$n" --title "T$n" --mode micro >/dev/null); done
(cd "$lv" && bash "$BOARD" set t1 status=in_progress >/dev/null && bash "$BOARD" branch t1 >/dev/null \
  && bash "$BOARD" set t2 status=rework >/dev/null && bash "$BOARD" branch t2 >/dev/null \
  && bash "$BOARD" set t3 status=review >/dev/null)
git -C "$lv" worktree add -q "$tmp/live-wt1" team/live/t1
git -C "$lv" worktree add -q "$tmp/live-wt2" team/live/t2
mkdir -p "$tmp/live-wt1/.bf/sessions"
printf '{"slug":"s","build_timestamp":"20260102T03","mode":"micro","phase":"execute","phase_status":"in_progress","updated_at":"2026-01-02T03:04:05+00:00"}\n' \
  > "$tmp/live-wt1/.bf/sessions/build-state.json"
live_log="$lv/.bf/team/live/events.jsonl"
out=$(cd "$lv" && bash "$BOARD" status)
check "in_progress task shows the phase from its worktree" "[t for t in d['tasks'] if t['id']=='t1'][0]['phase']=='execute' and [t for t in d['tasks'] if t['id']=='t1'][0]['phase_status']=='in_progress' and [t for t in d['tasks'] if t['id']=='t1'][0]['updated_at'].startswith('2026-01-02') and os.path.realpath([t for t in d['tasks'] if t['id']=='t1'][0]['live_worktree'])==os.path.realpath('$tmp/live-wt1')" "$out"
check "a worktree without build-state.json gives empty strings" "{k:v for k,v in [t for t in d['tasks'] if t['id']=='t2'][0].items() if k in ('phase','phase_status','updated_at')}=={'phase':'','phase_status':'','updated_at':''} and os.path.realpath([t for t in d['tasks'] if t['id']=='t2'][0]['live_worktree'])==os.path.realpath('$tmp/live-wt2')" "$out"
check "a running task with no branch has empty live fields" "[t for t in d['tasks'] if t['id']=='t3'][0]['live_worktree']=='' and [t for t in d['tasks'] if t['id']=='t3'][0]['phase']==''" "$out"
check "a todo task has no live fields" "not {'live_worktree','phase','phase_status','updated_at'} & set([t for t in d['tasks'] if t['id']=='t4'][0])" "$out"
(cd "$lv" && bash "$BOARD" add t5 --title "T5" --mode micro >/dev/null && bash "$BOARD" set t5 status=in_progress >/dev/null && bash "$BOARD" branch t5 >/dev/null)
mkdir -p "$lv/.bf/sessions"
printf '{"slug":"s","build_timestamp":"20260102T03","mode":"micro","phase":"execute","phase_status":"in_progress","updated_at":"2026-01-02T03:04:05+00:00"}\n' > "$lv/.bf/sessions/build-state.json"
live_lines=$(wc -l < "$live_log")
out=$(cd "$lv" && bash "$BOARD" status)
check "a running task with a branch and no worktree has empty live fields" "[t for t in d['tasks'] if t['id']=='t5'][0]['live_worktree']=='' and [t for t in d['tasks'] if t['id']=='t5'][0]['phase']==''" "$out"
printf 'not json' > "$tmp/live-wt1/.bf/sessions/build-state.json"
out=$(cd "$lv" && bash "$BOARD" status)
check "an unreadable build-state.json gives empty strings" "[t for t in d['tasks'] if t['id']=='t1'][0]['phase']=='' and [t for t in d['tasks'] if t['id']=='t1'][0]['live_worktree']!=''" "$out"
[ "$(wc -l < "$live_log")" = "$live_lines" ] || { echo "FAIL: status wrote an event"; exit 1; }
pass=$((pass + 1))

# prune-harness: stale harness worktrees. Every rule keeps a worktree that fails it.
backdate() {  # backdate <path>... : set the mtime of each path and everything under it to ten days ago
  python3 - "$@" <<'PY'
import os, sys, time
old = time.time() - 10 * 86400
for top in sys.argv[1:]:
    for d, dirs, names in os.walk(top):
        for n in dirs + names + ['']:
            f = os.path.join(d, n) if n else d
            try:
                os.utime(f, (old, old), follow_symlinks=False)
            except OSError:
                pass
PY
}
ph="$tmp/prune"
mkdir -p "$ph" && ( cd "$ph" && git init -q -b main && printf 'x\n' > x.txt && git add . && git commit -qm init )
printf '.claude/\n*.cache\n' >> "$ph/.git/info/exclude"
(cd "$ph" && bash "$BOARD" init --slug ph < /dev/null >/dev/null)
(cd "$ph" && bash "$BOARD" add b1 --title "On the board" --mode micro >/dev/null)
for n in ok dirty uniq board new; do
  git -C "$ph" worktree add -q --lock -b "worktree-agent-$n" "$ph/.claude/worktrees/agent-$n" HEAD
done
printf 'stray\n' > "$ph/.claude/worktrees/agent-dirty/stray.txt"
printf 'junk\n' > "$ph/.claude/worktrees/agent-ok/build.cache"
printf 'u\n' > "$ph/.claude/worktrees/agent-uniq/u.txt"
git -C "$ph/.claude/worktrees/agent-uniq" add u.txt && git -C "$ph/.claude/worktrees/agent-uniq" commit -qm unique
(cd "$ph" && bash "$BOARD" set b1 "worktree=$ph/.claude/worktrees/agent-board" >/dev/null)
for n in ok dirty uniq board; do
  backdate "$ph/.claude/worktrees/agent-$n" "$ph/.git/worktrees/agent-$n"
done
plog="$ph/.bf/team/ph/events.jsonl"
lines_before=$(wc -l < "$plog")
out=$(cd "$ph" && bash "$BOARD" prune-harness)
check "prune-harness dry run lists only the merged clean old worktree" "d['applied'] is False and d['older_than_days']==1 and [r['branch'] for r in d['removable']]==['worktree-agent-ok'] and d['removable'][0]['ignored']==['build.cache'] and d['removable'][0]['ignored_count']==1 and {k['path'].rsplit('-',1)[1]:k['reason'] for k in d['kept']}=={'dirty':'dirty','uniq':'unique_commits','board':'on_board','new':'recent'} and d['removed']==[] and d['harness_deleted']==[]" "$out"
for n in ok dirty uniq board new; do
  [ -d "$ph/.claude/worktrees/agent-$n" ] || { echo "FAIL: dry run removed agent-$n"; exit 1; }
done
[ "$(wc -l < "$plog")" = "$lines_before" ] || { echo "FAIL: dry run wrote an event"; exit 1; }
out=$(cd "$ph" && bash "$BOARD" prune-harness --older-than 30)
check "a longer age keeps every worktree as recent" "d['removable']==[] and d['older_than_days']==30 and len(d['kept'])==5 and {k['reason'] for k in d['kept']}=={'recent'}" "$out"
out=$(cd "$ph" && bash "$BOARD" prune-harness --older-than abc || true)
check "a bad age is refused" "d['error']=='bad_args'" "$out"
out=$(cd "$ph" && bash "$BOARD" prune-harness --older-than -1 || true)
check "a negative age is refused" "d['error']=='bad_args'" "$out"
printf '%s\n' "$ph/.claude/worktrees/agent-ok" > "$tmp/ph-approved.txt"
out=$(cd "$ph" && bash "$BOARD" prune-harness --apply < "$tmp/ph-approved.txt")
check "prune-harness --apply removes it and its branch" "d['applied'] and len(d['removed'])==1 and d['removed'][0].endswith('agent-ok') and d['harness_deleted']==['worktree-agent-ok'] and d['harness_kept']==[] and len(d['kept'])==4" "$out"
[ ! -d "$ph/.claude/worktrees/agent-ok" ] || { echo "FAIL: --apply left the worktree"; exit 1; }
! git -C "$ph" rev-parse --verify --quiet refs/heads/worktree-agent-ok >/dev/null || { echo "FAIL: --apply left the branch"; exit 1; }
for n in dirty uniq board new; do
  [ -d "$ph/.claude/worktrees/agent-$n" ] || { echo "FAIL: --apply removed agent-$n"; exit 1; }
  git -C "$ph" rev-parse --verify --quiet "refs/heads/worktree-agent-$n" >/dev/null || { echo "FAIL: --apply deleted the branch of agent-$n"; exit 1; }
done
[ "$(($(wc -l < "$plog")))" = "$((lines_before + 1))" ] || { echo "FAIL: --apply did not log one event"; exit 1; }
out=$(tail -n 1 "$plog" | python3 -c "import json,sys;print(json.dumps(json.load(sys.stdin)))")
check "prune-harness logs its result" "d['cmd']=='prune-harness' and d['id'] is None and d['changes'] is None and d['result']['harness_deleted']==['worktree-agent-ok']" "$out"

# Other harness branches do not vouch for a commit. Two old worktrees on one unique commit stay.
# A recent file under .bf/ counts as activity.
pk="$tmp/prune-keep"
mkdir -p "$pk" && ( cd "$pk" && git init -q -b main && printf 'x\n' > x.txt && git add . && git commit -qm init )
git -C "$pk" worktree add -q --lock -b worktree-agent-one "$pk/.claude/worktrees/agent-one" HEAD
printf 'u\n' > "$pk/.claude/worktrees/agent-one/u.txt"
git -C "$pk/.claude/worktrees/agent-one" add u.txt && git -C "$pk/.claude/worktrees/agent-one" commit -qm unique
git -C "$pk" worktree add -q --lock -b worktree-agent-two "$pk/.claude/worktrees/agent-two" worktree-agent-one
git -C "$pk" worktree add -q --lock -b worktree-agent-live "$pk/.claude/worktrees/agent-live" main
mkdir "$pk/.claude/worktrees/agent-live/.bf"
printf 'busy\n' > "$pk/.claude/worktrees/agent-live/.bf/log.txt"
backdate "$pk/.claude/worktrees/agent-one" "$pk/.git/worktrees/agent-one" "$pk/.claude/worktrees/agent-two" \
  "$pk/.git/worktrees/agent-two" "$pk/.claude/worktrees/agent-live" "$pk/.git/worktrees/agent-live"
python3 -c "import os,sys; os.utime(sys.argv[1], None)" "$pk/.claude/worktrees/agent-live/.bf/log.txt"
out=$(cd "$pk" && bash "$BOARD" prune-harness)
check "two worktrees on one unique commit are both kept, and a recent .bf file keeps a worktree" "d['removable']==[] and {k['path'].rsplit('-',1)[1]:k['reason'] for k in d['kept']}=={'one':'unique_commits','two':'unique_commits','live':'recent'}" "$out"

# With no run, prune-harness still works and writes no event file.
np="$tmp/prune-norun"
mkdir -p "$np" && ( cd "$np" && git init -q -b main && printf 'x\n' > x.txt && git add . && git commit -qm init )
git -C "$np" worktree add -q --lock -b worktree-agent-ok "$np/.claude/worktrees/agent-ok" HEAD
backdate "$np/.claude/worktrees/agent-ok" "$np/.git/worktrees/agent-ok"
printf '%s\n' "$np/.claude/worktrees/agent-ok" > "$tmp/np-approved.txt"
out=$(cd "$np" && bash "$BOARD" prune-harness --apply < "$tmp/np-approved.txt")
check "prune-harness works without a run" "d['applied'] and d['removable'][0]['ignored']==[] and d['removable'][0]['ignored_count']==0 and d['harness_deleted']==['worktree-agent-ok'] and len(d['removed'])==1" "$out"
[ ! -e "$np/.bf" ] || { echo "FAIL: prune-harness with no run wrote under .bf"; exit 1; }
pass=$((pass + 1))

# One repo for the approved-list cases. cap has 25 ignored files, ra a relative gitdir, rf an ignored dir that
# cannot be deleted, c3a and c3b two removable worktrees, and miss-a, miss-u and miss-n three whose directory is gone (miss-n is not locked).
pa="$tmp/prune-apply"
mkdir -p "$pa" && ( cd "$pa" && git init -q -b main && printf 'x\n' > x.txt && git add . && git commit -qm init )
printf '.claude/\n*.cache\n' >> "$pa/.git/info/exclude"
for n in cap ra rf c3a c3b miss-a miss-u; do
  git -C "$pa" worktree add -q --lock -b "worktree-agent-$n" "$pa/.claude/worktrees/agent-$n" HEAD
done
for i in $(seq 25); do printf 'j\n' > "$pa/.claude/worktrees/agent-cap/f$i.cache"; done
printf 'gitdir: ../../../.git/worktrees/agent-ra\n' > "$pa/.claude/worktrees/agent-ra/.git"
mkdir "$pa/.claude/worktrees/agent-rf/junk.cache" && printf 'j\n' > "$pa/.claude/worktrees/agent-rf/junk.cache/f"
for n in cap ra rf c3a c3b; do
  backdate "$pa/.claude/worktrees/agent-$n" "$pa/.git/worktrees/agent-$n"
done
git -C "$pa" worktree add -q -b worktree-agent-miss-n "$pa/.claude/worktrees/agent-miss-n" HEAD
rm -rf "$pa/.claude/worktrees/agent-miss-a" "$pa/.claude/worktrees/agent-miss-u" "$pa/.claude/worktrees/agent-miss-n"
chmod a-w "$pa/.claude/worktrees/agent-rf/junk.cache"
out=$(cd "$pa" && bash "$BOARD" prune-harness)
check "a dry run lists missing, relative-gitdir and capped entries as removable" "d['kept']==[] and {r['path'].rsplit('agent-',1)[1] for r in d['removable']}=={'cap','ra','rf','c3a','c3b','miss-a','miss-u','miss-n'} and [r for r in d['removable'] if r['path'].endswith('agent-cap')][0]['ignored_count']==25 and len([r for r in d['removable'] if r['path'].endswith('agent-cap')][0]['ignored'])==20 and all(r['missing']==('miss' in r['path']) for r in d['removable']) and all(r['ignored']==[] and r['ignored_count']==0 for r in d['removable'] if r['missing'])" "$out"
printf '%s\n' "$pa/.claude/worktrees/agent-cap" "$pa/.claude/worktrees/agent-ra" "$pa/.claude/worktrees/agent-rf" \
  "$pa/.claude/worktrees/agent-c3a" "$pa/.claude/worktrees/agent-miss-a" "" "$pa/.claude/worktrees/agent-nosuch" > "$tmp/pa-approved.txt"
out=$(cd "$pa" && bash "$BOARD" prune-harness --apply < "$tmp/pa-approved.txt")
chmod u+w "$pa/.claude/worktrees/agent-rf/junk.cache"
check "--apply changes only approved paths and reports every other one" "{r['path'].rsplit('agent-',1)[1] for r in d['removable']}=={'cap','ra','c3a','miss-a'} and {p.rsplit('agent-',1)[1] for p in d['removed']}=={'cap','ra','c3a','miss-a'} and {k['path'].rsplit('agent-',1)[1]:k['reason'] for k in d['kept']}=={'rf':'remove_failed','c3b':'not_approved','miss-u':'not_approved','miss-n':'not_approved','nosuch':'not_harness'} and sorted(d['harness_deleted'])==['worktree-agent-c3a','worktree-agent-cap','worktree-agent-miss-a','worktree-agent-ra'] and d['harness_kept']==[]" "$out"
for n in c3b rf; do
  [ -d "$pa/.claude/worktrees/agent-$n" ] || { echo "FAIL: --apply removed agent-$n"; exit 1; }
  git -C "$pa" rev-parse --verify --quiet "refs/heads/worktree-agent-$n" >/dev/null || { echo "FAIL: --apply deleted the branch of agent-$n"; exit 1; }
done
git -C "$pa" rev-parse --verify --quiet refs/heads/worktree-agent-miss-u >/dev/null || { echo "FAIL: --apply deleted the branch of an unapproved missing entry"; exit 1; }
listed=$(git -C "$pa" worktree list --porcelain)
case "$listed" in *agent-miss-a*) echo "FAIL: approved missing entry still registered"; exit 1;; esac
case "$listed" in *agent-miss-u*) ;; *) echo "FAIL: unapproved missing entry was pruned"; exit 1;; esac
case "$listed" in *agent-miss-n*) ;; *) echo "FAIL: unapproved unlocked missing entry was pruned"; exit 1;; esac
git -C "$pa" rev-parse --verify --quiet refs/heads/worktree-agent-miss-n >/dev/null || { echo "FAIL: --apply deleted the branch of an unapproved unlocked missing entry"; exit 1; }
case "$listed" in *agent-cap*|*agent-ra*|*agent-c3a*) echo "FAIL: a removed worktree is still registered"; exit 1;; esac
pass=$((pass + 1))

# A merge that git refuses is blocked, not a conflict. Only unmerged files make a conflict, and a path with a space stays whole.
mkrepo() {  # mkrepo <dir>: a repo with a.txt and b.txt on main
  mkdir -p "$1" && ( cd "$1" && git init -q -b main && printf 'a\n' > a.txt && printf 'b\n' > b.txt && git add . && git commit -qm init )
}
bl="$tmp/blocked"
mkrepo "$bl"
(cd "$bl" && bash "$BOARD" init --slug blk < /dev/null >/dev/null && bash "$BOARD" add t1 --title "T1" --mode micro >/dev/null \
  && bash "$BOARD" branch t1 >/dev/null && bash "$BOARD" add t2 --title "T2" --mode micro >/dev/null && bash "$BOARD" branch t2 >/dev/null)
git -C "$bl" worktree add -q "$tmp/blk-wt1" team/blk/t1
printf 'new\n' > "$tmp/blk-wt1/added.txt" && git -C "$tmp/blk-wt1" add added.txt && git -C "$tmp/blk-wt1" commit -qm "t1 adds a file"
(cd "$bl" && bash "$BOARD" set t1 status=review "worktree=$tmp/blk-wt1" >/dev/null)
printf 'mine\n' > "$bl/added.txt"
head_before=$(git -C "$bl" rev-parse HEAD)
out=$(cd "$bl" && bash "$BOARD" merge t1)
check "a blocked merge is not a conflict" "d['merged'] is False and d['conflict'] is False and d['blocked'] is True and 'added.txt' in d['detail']" "$out"
[ "$(git -C "$bl" rev-parse HEAD)" = "$head_before" ] && [ "$(cat "$bl/added.txt")" = "mine" ] || { echo "FAIL: a blocked merge changed the lead checkout"; exit 1; }
out=$(cd "$bl" && bash "$BOARD" status)
check "a blocked merge leaves the task in review" "[t['status'] for t in d['tasks'] if t['id']=='t1']==['review']" "$out"
[ -d "$tmp/blk-wt1" ] || { echo "FAIL: a blocked merge removed the task worktree"; exit 1; }
rm "$bl/added.txt"
out=$(cd "$bl" && bash "$BOARD" merge t1)
check "the same merge succeeds once the cause is gone" "d['merged'] is True" "$out"
git -C "$bl" worktree add -q "$tmp/blk-wt2" team/blk/t2
printf 'two\n' > "$tmp/blk-wt2/sp ace.txt" && git -C "$tmp/blk-wt2" add "sp ace.txt" && git -C "$tmp/blk-wt2" commit -qm "t2 adds sp ace"
printf 'one\n' > "$bl/sp ace.txt" && git -C "$bl" add "sp ace.txt" && git -C "$bl" commit -qm "lead adds sp ace"
(cd "$bl" && bash "$BOARD" set t2 status=review "worktree=$tmp/blk-wt2" >/dev/null)
out=$(cd "$bl" && bash "$BOARD" merge t2)
check "a conflict on a path with a space lists it whole" "d['merged'] is False and d['conflict'] is True and d['files']==['sp ace.txt']" "$out"
[ ! -e "$bl/.git/MERGE_HEAD" ] && [ -z "$(git -C "$bl" status --porcelain --untracked-files=no)" ] || { echo "FAIL: the conflicting merge was not aborted"; exit 1; }
pass=$((pass + 1))

# A run started in a linked worktree: the run state stays in the main checkout, and the lead's checkout is the
# worktree it started in. Branch checks, checkouts and merges never touch the main checkout.
lr="$tmp/lead-repo"
mkrepo "$lr"
git -C "$lr" worktree add -q -b side-a "$tmp/lead wt" main
lw="$tmp/lead wt"
lw_real=$(cd "$lw" && pwd -P)
out=$(cd "$lw" && bash "$BOARD" init --slug lw --branch current < /dev/null)
check "init from a linked worktree adopts its branch and names it as root" "d['feature_branch']=='side-a' and os.path.realpath(d['root'])=='$lw_real' and not d['created_branch']" "$out"
[ "$(git -C "$lr" branch --show-current)" = "main" ] || { echo "FAIL: init switched the main checkout"; exit 1; }
[ -f "$lr/.bf/team/lw/board.json" ] || { echo "FAIL: the run state is not in the main checkout"; exit 1; }
out=$(cd "$lw" && bash "$BOARD" paths)
check "paths from the lead worktree names it as root" "os.path.realpath(d['root'])=='$lw_real' and d['feature_branch']=='side-a'" "$out"
(cd "$lw" && bash "$BOARD" add t1 --title "T1" --mode micro >/dev/null && bash "$BOARD" branch t1 >/dev/null)
git -C "$lr" worktree add -q "$tmp/lead-task1" team/lw/t1
out=$(cd "$tmp/lead-task1" && bash "$BOARD" paths)
check "paths from a task worktree finds the run and still names the lead worktree" "d['slug']=='lw' and os.path.realpath(d['root'])=='$lw_real'" "$out"
out=$(cd "$tmp/lead-task1" && bash "$BOARD" status)
check "status from a task worktree finds the run" "d['slug']=='lw'" "$out"
out=$(cd "$lr" && bash "$BOARD" init --slug lw < /dev/null || true)
check "resume from another checkout is refused and names the recorded one" "d['error']=='wrong_checkout' and '$lw_real' in os.path.realpath(d['detail']).replace('$lw','$lw_real')" "$out"
out=$(cd "$lw" && bash "$BOARD" init --slug lw < /dev/null)
check "resume from the recorded checkout works" "d['resumed'] and os.path.realpath(d['root'])=='$lw_real'" "$out"
pass=$((pass + 1))

# The lead's checkout is never removed, and a merge lands in it, not in the main checkout.
printf 'lead work\n' > "$tmp/lead-task1/t1.txt" && git -C "$tmp/lead-task1" add t1.txt && git -C "$tmp/lead-task1" commit -qm t1
out=$(cd "$lw" && bash "$BOARD" repo selfwt --path "$lw" || true)
check "the lead worktree is the session repo, not another repo" "d['error']=='session_repo'" "$out"
(cd "$lw" && bash "$BOARD" set t1 "worktree=$lw" status=done >/dev/null)
out=$(cd "$lw" && bash "$BOARD" cleanup)
check "cleanup skips the lead checkout" "d['removed']==[] and d['kept']==[]" "$out"
[ -e "$lw/.git" ] || { echo "FAIL: cleanup removed the lead checkout"; exit 1; }
(cd "$lw" && bash "$BOARD" set t1 "worktree=$tmp/lead-task1" status=review >/dev/null)
out=$(cd "$lw" && bash "$BOARD" merge t1)
check "merge lands in the lead checkout" "d['merged'] is True and d['worktree_kept']==''" "$out"
[ -f "$lw/t1.txt" ] && [ ! -e "$lr/t1.txt" ] && [ "$(git -C "$lr" branch --show-current)" = "main" ] || { echo "FAIL: the merge did not stay in the lead checkout"; exit 1; }
(cd "$lw" && bash "$BOARD" add t2 --title "T2" --mode micro >/dev/null && bash "$BOARD" branch t2 >/dev/null)
git -C "$lw" checkout -q team/lw/t2
(cd "$lw" && bash "$BOARD" set t2 "worktree=$lw" status=done >/dev/null)
out=$(cd "$lw" && bash "$BOARD" merge t2 || true)
check "merge with the lead checkout recorded as the task worktree keeps it" "d.get('error')=='wrong_branch' or d.get('worktree_kept','')==''" "$out"
[ -e "$lw/.git" ] || { echo "FAIL: merge removed the lead checkout"; exit 1; }
git -C "$lw" checkout -q side-a
(cd "$lw" && bash "$BOARD" set t2 status=dropped worktree= >/dev/null)

# A lead that sits under .claude/worktrees/agent-* is never a prune-harness candidate.
printf '.claude/\n' >> "$lr/.git/info/exclude"
mkrepo "$tmp/lead-harness"
hl="$tmp/lead-harness/.claude/worktrees/agent-lead"
printf '.claude/\n' >> "$tmp/lead-harness/.git/info/exclude"
git -C "$tmp/lead-harness" worktree add -q -b worktree-agent-lead "$hl" main
out=$(cd "$hl" && bash "$BOARD" init --slug hl --branch current < /dev/null)
check "a run can start in a harness worktree" "d['feature_branch']=='worktree-agent-lead'" "$out"
backdate "$hl" "$tmp/lead-harness/.git/worktrees/agent-lead"
out=$(cd "$tmp/lead-harness" && bash "$BOARD" prune-harness)
check "prune-harness never lists the lead checkout" "all(not r['path'].endswith('agent-lead') for r in d['removable']) and all(not k['path'].endswith('agent-lead') for k in d['kept'])" "$out"

# A board from before lead_checkout falls back to the main checkout.
python3 - "$lr/.bf/team/lw/board.json" <<'PY'
import json, sys
b = json.load(open(sys.argv[1]))
del b['lead_checkout']
json.dump(b, open(sys.argv[1], 'w'))
PY
out=$(cd "$lw" && bash "$BOARD" init --slug lw < /dev/null || true)
check "an old board names the main checkout as recorded" "d['error']=='wrong_checkout' and os.path.realpath(d['detail'].split(' ')[6].rstrip('.'))==os.path.realpath('$lr')" "$out"
out=$(cd "$lr" && bash "$BOARD" paths)
check "an old board has the main checkout as lead" "os.path.realpath(d['root'])==os.path.realpath('$lr')" "$out"

# The recorded checkout is gone: status says so, and init from another checkout adopts it.
python3 - "$lr/.bf/team/lw/board.json" "$lw" <<'PY'
import json, sys
b = json.load(open(sys.argv[1]))
b['lead_checkout'] = sys.argv[2]
json.dump(b, open(sys.argv[1], 'w'))
PY
git -C "$lr" worktree remove --force "$lw"
out=$(cd "$lr" && bash "$BOARD" status || true)
check "a gone lead checkout is named" "d['error']=='lead_checkout_missing'" "$out"
out=$(cd "$lr" && bash "$BOARD" init --slug lw < /dev/null)
check "resume adopts the current checkout when the recorded one is gone" "d['resumed'] and os.path.realpath(d['root'])==os.path.realpath('$lr') and d['feature_branch']=='side-a'" "$out"
[ "$(git -C "$lr" branch --show-current)" = "side-a" ] || { echo "FAIL: adopting did not check out the feature branch"; exit 1; }
git -C "$lr" checkout -q main
pass=$((pass + 1))

# recover: a re-spawned developer cannot check out a branch that the old worktree still holds. recover saves the
# old worktree's work in one rescue commit, detaches its HEAD and keeps the directory.
rc_repo="$tmp/recover"
mkrepo "$rc_repo"
printf '__pycache__/\n' >> "$rc_repo/.git/info/exclude"
(cd "$rc_repo" && bash "$BOARD" init --slug rec < /dev/null >/dev/null)
for n in 1 2 3 4 5 6 7 8 9 10; do (cd "$rc_repo" && bash "$BOARD" add "t$n" --title "T$n" --mode micro >/dev/null && bash "$BOARD" branch "t$n" >/dev/null); done
old="$tmp/old wt"
git -C "$rc_repo" worktree add -q --lock "$old" team/rec/t1
printf 'done\n' > "$old/c.txt" && git -C "$old" add c.txt && git -C "$old" commit -qm "t1 committed work"
printf 'edit\n' >> "$old/a.txt"
printf 'new\n' > "$old/new file.txt"
mkdir -p "$old/pkg/__pycache__" "$old/.bf/sessions" && printf 'pyc\n' > "$old/pkg/__pycache__/m.pyc" && printf 'log\n' > "$old/.bf/sessions/log.md"
(cd "$rc_repo" && bash "$BOARD" set t1 status=in_progress "worktree=$old" >/dev/null)
if git -C "$rc_repo" worktree add -q "$tmp/new wt" team/rec/t1 2>/dev/null; then echo "FAIL: the old worktree does not hold the branch"; exit 1; fi
out=$(cd "$rc_repo" && bash "$BOARD" recover t1 || true)
check "recover commits the uncommitted work and detaches the old worktree" "d['recovered'] is True and os.path.realpath(d['old_worktree'])==os.path.realpath('$old') and len(d['wip_commit'])==40 and sorted(d['files'])==['a.txt','new file.txt']" "$out"
wip=$(python3 -c "import json,sys;print(json.load(sys.stdin)['wip_commit'])" <<<"$out")
[ "$(git -C "$rc_repo" rev-parse team/rec/t1)" = "$wip" ] || { echo "FAIL: the rescue commit is not the tip of the task branch"; exit 1; }
[ "$(git -C "$rc_repo" show --name-only --format= "$wip" | sort | paste -sd, -)" = "a.txt,new file.txt" ] || { echo "FAIL: the rescue commit holds the wrong files"; exit 1; }
[ -z "$(git -C "$old" branch --show-current)" ] && [ -d "$old" ] && [ -f "$old/pkg/__pycache__/m.pyc" ] && [ -f "$old/.bf/sessions/log.md" ] || { echo "FAIL: the old worktree is not detached and intact"; exit 1; }
git -C "$rc_repo" worktree add -q "$tmp/new wt" team/rec/t1 || { echo "FAIL: the branch is still held"; exit 1; }
[ -f "$tmp/new wt/c.txt" ] && [ "$(tail -n1 "$tmp/new wt/a.txt")" = "edit" ] || { echo "FAIL: the new worktree lacks the saved work"; exit 1; }
out=$(python3 -c "import json;print(json.dumps([t for t in json.load(open('$rc_repo/.bf/team/rec/board.json'))['tasks'] if t['id']=='t1'][0]))")
check "the board no longer points at the old worktree" "d['worktree']=='' and d['status']=='in_progress'" "$out"
rlog="$rc_repo/.bf/team/rec/events.jsonl"
out=$(tail -n 1 "$rlog" | python3 -c "import json,sys;print(json.dumps(json.load(sys.stdin)))")
check "recover logs one event" "d['cmd']=='recover' and d['id']=='t1' and d['result']['recovered'] is True" "$out"
git -C "$old" checkout -q --detach 2>/dev/null || true
git -C "$rc_repo" worktree remove --force "$tmp/new wt"
lines_before=$(wc -l < "$rlog")
undo1=$(git -C "$rc_repo" rev-parse team/rec/t1~1)
out=$(cd "$rc_repo" && bash "$BOARD" recover t1 || true)
check "recover with no old worktree succeeds and changes nothing" "d['recovered'] is False and d['blocked'] is False and d['old_worktree']=='' and d['wip_commit']=='' and d['rescue_commits']==['$wip'] and d['undo_to']=='$undo1'" "$out"
[ "$(wc -l < "$rlog")" = "$lines_before" ] || { echo "FAIL: a recover that changed nothing wrote an event"; exit 1; }

# A clean old worktree gives no rescue commit, and its branch is still freed.
clean="$tmp/clean wt"
git -C "$rc_repo" worktree add -q "$clean" team/rec/t2
tip=$(git -C "$rc_repo" rev-parse team/rec/t2)
out=$(cd "$rc_repo" && bash "$BOARD" recover t2 || true)
check "a clean old worktree gives an empty rescue commit" "d['recovered'] is True and d['wip_commit']=='' and d['files']==[]" "$out"
[ "$(git -C "$rc_repo" rev-parse team/rec/t2)" = "$tip" ] && [ -z "$(git -C "$clean" branch --show-current)" ] || { echo "FAIL: a clean recover moved the branch or left it checked out"; exit 1; }

# A staged deletion is already in the index, and git add can fail on its path. recover leaves it out of the
# add call, and the commit still takes the deletion.
sd="$tmp/staged del wt"
git -C "$rc_repo" worktree add -q "$sd" team/rec/t5
git -C "$sd" rm -q b.txt && printf 'edit\n' >> "$sd/a.txt"
out=$(cd "$rc_repo" && bash "$BOARD" recover t5 || true)
check "a staged deletion next to another edit is saved" "d['recovered'] is True and len(d['wip_commit'])==40 and sorted(d['files'])==['a.txt','b.txt']" "$out"
[ "$(git -C "$rc_repo" show --name-status --format= team/rec/t5 | sort | paste -sd, -)" = "D	b.txt,M	a.txt" ] || { echo "FAIL: the rescue commit lacks the deletion or the edit"; exit 1; }

sd="$tmp/staged del only wt"
git -C "$rc_repo" worktree add -q "$sd" team/rec/t6
git -C "$sd" rm -q b.txt
out=$(cd "$rc_repo" && bash "$BOARD" recover t6 || true)
check "a staged deletion alone is saved" "d['recovered'] is True and len(d['wip_commit'])==40 and d['files']==['b.txt']" "$out"
[ "$(git -C "$rc_repo" show --name-status --format= team/rec/t6)" = "D	b.txt" ] || { echo "FAIL: the rescue commit lacks the deletion"; exit 1; }

sd="$tmp/staged del again wt"
git -C "$rc_repo" worktree add -q "$sd" team/rec/t7
git -C "$sd" rm -q b.txt && printf 'again\n' > "$sd/b.txt"
out=$(cd "$rc_repo" && bash "$BOARD" recover t7 || true)
check "a file removed with git rm and created again is saved once" "d['recovered'] is True and d['files']==['b.txt']" "$out"
[ "$(git -C "$rc_repo" show team/rec/t7:b.txt)" = "again" ] || { echo "FAIL: the rescue commit lacks the new content"; exit 1; }

sd="$tmp/untracked ignored wt"
git -C "$rc_repo" worktree add -q "$sd" team/rec/t8
git -C "$sd" rm -q --cached b.txt && printf 'b.txt\n' > "$sd/.gitignore"
out=$(cd "$rc_repo" && bash "$BOARD" recover t8 || true)
check "a file taken out of git and now ignored is saved as a deletion" "d['recovered'] is True and d['files']==['.gitignore','b.txt']" "$out"
[ "$(git -C "$rc_repo" show --name-status --format= team/rec/t8 | sort | paste -sd, -)" = "A	.gitignore,D	b.txt" ] && [ -f "$sd/b.txt" ] || { echo "FAIL: the rescue commit lacks the deletion, or the ignored file is gone"; exit 1; }

# Changes that cancel out leave nothing to commit. The branch is still freed.
sd="$tmp/untracked same wt"
git -C "$rc_repo" worktree add -q "$sd" team/rec/t9
git -C "$sd" rm -q --cached b.txt
out=$(cd "$rc_repo" && bash "$BOARD" recover t9 || true)
check "a file taken out of the index but unchanged gives no rescue commit" "d['recovered'] is True and d['wip_commit']=='' and d['files']==[]" "$out"
sd="$tmp/added deleted wt"
git -C "$rc_repo" worktree add -q "$sd" team/rec/t10
printf 'n\n' > "$sd/n.txt" && git -C "$sd" add n.txt && rm "$sd/n.txt"
out=$(cd "$rc_repo" && bash "$BOARD" recover t10 || true)
check "a file added and then deleted gives no rescue commit" "d['recovered'] is True and d['wip_commit']=='' and d['files']==[]" "$out"
[ -z "$(git -C "$sd" branch --show-current)" ] || { echo "FAIL: the branch is still held"; exit 1; }

# A rebase that stopped on a conflict leaves a detached HEAD, which git worktree list does not show as the branch.
printf 'lead\n' > "$rc_repo/a.txt" && git -C "$rc_repo" commit -qam "lead edits a"
reb="$tmp/rebase wt"
git -C "$rc_repo" worktree add -q "$reb" team/rec/t3
printf 'dev\n' > "$reb/a.txt" && git -C "$reb" commit -qam "t3 edits a"
git -C "$reb" rebase feat/rec >/dev/null 2>&1 || true
out=$(cd "$rc_repo" && bash "$BOARD" recover t3 || true)
check "a worktree in the middle of a rebase is left alone with a reason" "d['recovered'] is False and d['blocked'] is True and d['reason']=='rebase_in_progress' and os.path.realpath(d['old_worktree'])==os.path.realpath('$reb')" "$out"
[ -n "$(git -C "$reb" status --porcelain | grep '^UU')" ] || { echo "FAIL: recover touched the rebase"; exit 1; }
git -C "$reb" rebase --abort >/dev/null 2>&1 || true

# The branch checked out in the main checkout is never touched.
git -C "$rc_repo" checkout -q team/rec/t4
printf 'dirty\n' >> "$rc_repo/b.txt"
out=$(cd "$rc_repo" && bash "$BOARD" recover t4 || true)
check "a branch held by the lead checkout is left alone with a reason" "d['recovered'] is False and d['blocked'] is True and d['reason']=='held_by_lead_checkout'" "$out"
[ "$(git -C "$rc_repo" branch --show-current)" = "team/rec/t4" ] && [ "$(tail -n1 "$rc_repo/b.txt")" = "dirty" ] || { echo "FAIL: recover touched the lead checkout"; exit 1; }
git -C "$rc_repo" checkout -q -- b.txt && git -C "$rc_repo" checkout -q feat/rec

# An other-repo task changes nothing: recover returns the recorded checkout and branch.
rc_other="$tmp/recover-other"
mkrepo "$rc_other"
(cd "$rc_repo" && bash "$BOARD" repo api --path "$rc_other" >/dev/null && bash "$BOARD" add x1 --title "X1" --mode micro --repo api >/dev/null \
  && bash "$BOARD" set x1 branch=feat/x1 "worktree=$tmp/x1 checkout" status=in_progress >/dev/null)
lines_before=$(wc -l < "$rlog")
out=$(cd "$rc_repo" && bash "$BOARD" recover x1 || true)
check "an other-repo task gets its recorded checkout and branch back" "d['recovered'] is False and d['blocked'] is False and d['reason']=='other_repo' and d['checkout']=='$tmp/x1 checkout' and d['branch']=='feat/x1' and d['repo']=='api'" "$out"
[ "$(wc -l < "$rlog")" = "$lines_before" ] || { echo "FAIL: an other-repo recover wrote an event"; exit 1; }
out=$(cd "$rc_repo" && bash "$BOARD" recover nope || true)
check "recover of an unknown task fails" "d['error']=='unknown_task'" "$out"
pass=$((pass + 1))

# merge leaves an operation it did not start alone. The merge checkout can hold the user's own merge, with a staged result.
mg="$tmp/mg"
mkrepo "$mg"
(cd "$mg" && bash "$BOARD" init --slug mg < /dev/null >/dev/null && bash "$BOARD" add t1 --title "T1" --mode micro >/dev/null && bash "$BOARD" branch t1 >/dev/null)
git -C "$mg" worktree add -q "$tmp/mg-wt1" team/mg/t1
printf 'one\n' > "$tmp/mg-wt1/t1.txt" && git -C "$tmp/mg-wt1" add t1.txt && git -C "$tmp/mg-wt1" commit -qm "t1 adds a file"
(cd "$mg" && bash "$BOARD" set t1 status=review "worktree=$tmp/mg-wt1" >/dev/null)
git -C "$mg" checkout -q -b theirs main && printf 'o\n' > "$mg/o.txt" && git -C "$mg" add o.txt && git -C "$mg" commit -qm "theirs adds o"
git -C "$mg" checkout -q feat/mg
git -C "$mg" merge -q --no-commit --no-ff theirs
head_before=$(git -C "$mg" rev-parse HEAD)
out=$(cd "$mg" && bash "$BOARD" merge t1)
check "merge leaves the user's own merge alone and reports it" "d['merged'] is False and d['conflict'] is False and d['blocked'] is True and d['reason']=='merge_in_progress' and 'merge' in d['detail']" "$out"
[ -e "$mg/.git/MERGE_HEAD" ] && [ "$(git -C "$mg" rev-parse HEAD)" = "$head_before" ] && [ "$(git -C "$mg" diff --cached --name-only)" = "o.txt" ] || { echo "FAIL: merge aborted or changed the user's merge"; exit 1; }
git -C "$mg" merge --abort
printf 'lead\n' > "$mg/a.txt" && git -C "$mg" commit -qam "lead edits a"
git -C "$mg" checkout -q -b theirs2 main && printf 'theirs\n' > "$mg/a.txt" && git -C "$mg" commit -qam "theirs2 edits a"
git -C "$mg" checkout -q feat/mg
git -C "$mg" merge -q theirs2 >/dev/null 2>&1 || true
out=$(cd "$mg" && bash "$BOARD" merge t1)
check "merge leaves the user's conflicted merge alone" "d['merged'] is False and d['conflict'] is False and d['blocked'] is True and d['reason']=='merge_in_progress'" "$out"
[ -e "$mg/.git/MERGE_HEAD" ] && [ -n "$(git -C "$mg" diff --name-only --diff-filter=U)" ] || { echo "FAIL: merge aborted the user's conflicted merge"; exit 1; }
git -C "$mg" merge --abort
out=$(cd "$mg" && bash "$BOARD" merge t1)
check "the same merge succeeds once the user's merge is gone" "d['merged'] is True" "$out"

# A rescue commit of recover is checked by no hook. merge refuses a task branch that holds one.
(cd "$mg" && bash "$BOARD" add t2 --title "T2" --mode micro >/dev/null && bash "$BOARD" branch t2 >/dev/null)
git -C "$mg" worktree add -q "$tmp/mg-wt2" team/mg/t2
printf 'two\n' > "$tmp/mg-wt2/t2.txt" && git -C "$tmp/mg-wt2" add t2.txt && git -C "$tmp/mg-wt2" commit -qm "t2 adds a file"
printf 'secret\n' > "$tmp/mg-wt2/unsaved.txt"
(cd "$mg" && bash "$BOARD" set t2 status=review "worktree=$tmp/mg-wt2" >/dev/null)
out=$(cd "$mg" && bash "$BOARD" recover t2)
check "recover saves the unsaved file" "d['recovered'] is True and d['files']==['unsaved.txt']" "$out"
head_before=$(git -C "$mg" rev-parse HEAD)
undo2=$(git -C "$mg" rev-parse team/mg/t2~1)
out=$(cd "$mg" && bash "$BOARD" merge t2)
check "merge refuses a task branch with a rescue commit" "d['merged'] is False and d['conflict'] is False and d['blocked'] is False and d['reason']=='rescue_commit' and len(d['commits'])==1 and d['undo_to']=='$(git -C "$mg" rev-parse team/mg/t2~1)' and 'reset --soft '+d['undo_to'] in d['detail']" "$out"
[ "$(git -C "$mg" rev-parse HEAD)" = "$head_before" ] && [ ! -e "$mg/.git/MERGE_HEAD" ] || { echo "FAIL: a refused merge changed the lead checkout"; exit 1; }
out=$(cd "$mg" && bash "$BOARD" status)
check "a refused merge leaves the task in review" "[t['status'] for t in d['tasks'] if t['id']=='t2']==['review']" "$out"
git -C "$mg" worktree add -q "$tmp/mg-wt2b" team/mg/t2
git -C "$tmp/mg-wt2b" reset -q --soft "$undo2"
git -C "$tmp/mg-wt2b" commit -qm "t2 saves unsaved.txt again"
(cd "$mg" && bash "$BOARD" set t2 "worktree=$tmp/mg-wt2b" >/dev/null)
out=$(cd "$mg" && bash "$BOARD" merge t2)
check "merge accepts the branch once the rescue commit is undone" "d['merged'] is True" "$out"

# A hook must not stop the rescue. A failing pre-commit, prepare-commit-msg or post-checkout hook leaves recover whole.
hk="$tmp/hooks"
mkrepo "$hk"
(cd "$hk" && bash "$BOARD" init --slug hk < /dev/null >/dev/null)
for n in 1 2 3; do
  (cd "$hk" && bash "$BOARD" add "t$n" --title "T$n" --mode micro >/dev/null && bash "$BOARD" branch "t$n" >/dev/null)
  git -C "$hk" worktree add -q "$tmp/hk-wt$n" "team/hk/t$n"
  printf 'edit\n' >> "$tmp/hk-wt$n/a.txt"
  (cd "$hk" && bash "$BOARD" set "t$n" status=in_progress "worktree=$tmp/hk-wt$n" >/dev/null)
done
n=0
for hook in pre-commit prepare-commit-msg post-checkout; do
  n=$((n + 1))
  printf '#!/bin/sh\nexit 1\n' > "$hk/.git/hooks/$hook" && chmod +x "$hk/.git/hooks/$hook"
  out=$(cd "$hk" && bash "$BOARD" recover "t$n" || true)
  check "a failing $hook hook does not stop recover" "d['recovered'] is True and len(d['wip_commit'])==40 and d['files']==['a.txt']" "$out"
  [ "$(git -C "$hk" rev-parse "team/hk/t$n")" = "$(python3 -c "import json,sys;print(json.load(sys.stdin)['wip_commit'])" <<<"$out")" ] || { echo "FAIL: $hook: the rescue commit is not the branch tip"; exit 1; }
  [ -z "$(git -C "$tmp/hk-wt$n" branch --show-current)" ] || { echo "FAIL: $hook: the branch is still held"; exit 1; }
  rm "$hk/.git/hooks/$hook"
done
out=$(tail -n 1 "$hk/.bf/team/hk/events.jsonl" | python3 -c "import json,sys;print(json.dumps(json.load(sys.stdin)))")
check "a recover past a failing hook still logs its event" "d['cmd']=='recover' and d['id']=='t3' and d['result']['recovered'] is True" "$out"

# git can list the old worktree after its directory is gone. recover drops that one registration, whether or not it is locked.
ms="$tmp/missing"
mkrepo "$ms"
(cd "$ms" && bash "$BOARD" init --slug ms < /dev/null >/dev/null)
for n in 1 2; do (cd "$ms" && bash "$BOARD" add "t$n" --title "T$n" --mode micro >/dev/null && bash "$BOARD" branch "t$n" >/dev/null); done
git -C "$ms" worktree add -q --lock "$tmp/ms gone" team/ms/t1
git -C "$ms" worktree add -q "$tmp/ms other gone" team/ms/t2
(cd "$ms" && bash "$BOARD" set t1 status=in_progress "worktree=$tmp/ms gone" >/dev/null)
rm -rf "$tmp/ms gone" "$tmp/ms other gone"
lines_before=$(wc -l < "$ms/.bf/team/ms/events.jsonl")
out=$(cd "$ms" && bash "$BOARD" recover t1 || true)
check "recover of a missing directory without --drop-missing blocks and changes nothing" "d['recovered'] is False and d['blocked'] is True and d['reason']=='directory_missing' and d['directory_missing'] is True and os.path.realpath(d['old_worktree'])==os.path.realpath('$tmp/ms gone') and d['rescue_commits']==[] and d['undo_to']==''" "$out"
case "$(git -C "$ms" worktree list --porcelain)" in *"ms gone"*) ;; *) echo "FAIL: a recover without --drop-missing dropped the registration"; exit 1;; esac
[ "$(wc -l < "$ms/.bf/team/ms/events.jsonl")" = "$lines_before" ] || { echo "FAIL: a blocked recover wrote an event"; exit 1; }
out=$(cd "$ms" && bash "$BOARD" recover t1 --drop-missing || true)
check "recover --drop-missing drops the registration of a worktree whose directory is gone" "d['recovered'] is True and d['blocked'] is False and d['directory_missing'] is True and d['wip_commit']=='' and d['files']==[] and os.path.realpath(d['old_worktree'])==os.path.realpath('$tmp/ms gone')" "$out"
git -C "$ms" worktree add -q "$tmp/ms new" team/ms/t1 || { echo "FAIL: the branch is still held"; exit 1; }
listed=$(git -C "$ms" worktree list --porcelain)
case "$listed" in *"ms other gone"*) ;; *) echo "FAIL: recover pruned a worktree that is not the task's"; exit 1;; esac
out=$(python3 -c "import json;print(json.dumps([t for t in json.load(open('$ms/.bf/team/ms/board.json'))['tasks'] if t['id']=='t1'][0]))")
check "recover of a missing directory clears the board worktree" "d['worktree']=='' and d['status']=='in_progress'" "$out"
out=$(tail -n 1 "$ms/.bf/team/ms/events.jsonl" | python3 -c "import json,sys;print(json.dumps(json.load(sys.stdin)))")
check "recover of a missing directory logs one event" "d['cmd']=='recover' and d['id']=='t1' and d['result']['directory_missing'] is True and d['changes']['worktree'][1]==''" "$out"

# A lead worktree that was deleted with rm -rf stays registered in git and holds the feature branch. init drops only that registration.
ad="$tmp/adopt"
mkrepo "$ad"
git -C "$ad" worktree add -q -b side-b "$tmp/adopt wt" main
git -C "$ad" worktree add -q "$tmp/adopt other" -b side-c main
(cd "$tmp/adopt wt" && bash "$BOARD" init --slug ad --branch current < /dev/null >/dev/null)
git -C "$ad" worktree lock "$tmp/adopt wt"
rm -rf "$tmp/adopt wt" "$tmp/adopt other"
out=$(cd "$ad" && bash "$BOARD" init --slug ad < /dev/null || true)
check "resume adopts the current checkout when the recorded one was deleted without git" "d['resumed'] is True and d['feature_branch']=='side-b' and os.path.realpath(d['root'])==os.path.realpath('$ad')" "$out"
[ "$(git -C "$ad" branch --show-current)" = "side-b" ] || { echo "FAIL: adopting did not check out the feature branch"; exit 1; }
listed=$(git -C "$ad" worktree list --porcelain)
case "$listed" in *"adopt wt"*) echo "FAIL: the registration of the old lead worktree is still listed"; exit 1;; esac
case "$listed" in *"adopt other"*) ;; *) echo "FAIL: init pruned a worktree that is not the old lead"; exit 1;; esac
pass=$((pass + 1))

# Two rescues in a row. The first rescue commit is not the branch tip any more, so a developer cannot count back
# from HEAD. recover lists every rescue commit and the undo target, the parent of the oldest. One reset to that
# parent leaves a branch that merge accepts.
tr="$tmp/tworescue"
mkrepo "$tr"
(cd "$tr" && bash "$BOARD" init --slug tr < /dev/null >/dev/null)
for n in 1 2 3 4; do (cd "$tr" && bash "$BOARD" add "t$n" --title "T$n" --mode micro >/dev/null && bash "$BOARD" branch "t$n" >/dev/null); done
base1=$(git -C "$tr" rev-parse team/tr/t1)
git -C "$tr" worktree add -q "$tmp/tr-a" team/tr/t1
printf 'one\n' > "$tmp/tr-a/u1.txt"
(cd "$tr" && bash "$BOARD" recover t1 >/dev/null)
git -C "$tr" worktree add -q "$tmp/tr-b" team/tr/t1
printf 'two\n' > "$tmp/tr-b/u2.txt"
out=$(cd "$tr" && bash "$BOARD" recover t1)
check "a second rescue lists both rescue commits and the parent of the oldest" "d['recovered'] is True and len(d['rescue_commits'])==2 and d['rescue_commits'][1]==d['wip_commit'] and d['undo_to']=='$base1'" "$out"
git -C "$tr" worktree add -q "$tmp/tr-c" team/tr/t1
git -C "$tmp/tr-c" reset -q --soft "$base1"
git -C "$tmp/tr-c" commit -qm "t1 work, committed again"
(cd "$tr" && bash "$BOARD" set t1 status=review "worktree=$tmp/tr-c" >/dev/null)
out=$(cd "$tr" && bash "$BOARD" merge t1)
check "one reset to undo_to leaves a branch that merge accepts" "d['merged'] is True" "$out"

# A rescue, then a recover that saves nothing: the rescue commit is still on the branch, and recover still lists it.
git -C "$tr" worktree add -q "$tmp/tr-d" team/tr/t2
printf 'x\n' > "$tmp/tr-d/u3.txt"
(cd "$tr" && bash "$BOARD" recover t2 >/dev/null)
out=$(cd "$tr" && bash "$BOARD" recover t2)
check "a recover with no old worktree still lists the rescue commit" "d['reason']=='no_old_worktree' and len(d['rescue_commits'])==1 and d['undo_to']!=''" "$out"
git -C "$tr" worktree add -q "$tmp/tr-e" team/tr/t2
out=$(cd "$tr" && bash "$BOARD" recover t2)
check "a recover of a clean worktree saves nothing and still lists the rescue commit" "d['recovered'] is True and d['wip_commit']=='' and len(d['rescue_commits'])==1 and d['undo_to']!=''" "$out"

# prune-harness: a recovered harness worktree is skipped by the unique_commits rule only when its task is done and
# its HEAD is still the recorded one.
printf '.claude/\n' >> "$tr/.git/info/exclude"
hw="$tr/.claude/worktrees/agent-rc"
mkdir -p "$tr/.claude/worktrees"
git -C "$tr" worktree add -q -b worktree-agent-rc "$hw" main
git -C "$hw" checkout -q team/tr/t3
printf 'three\n' > "$hw/u4.txt"
(cd "$tr" && bash "$BOARD" set t3 status=in_progress >/dev/null && bash "$BOARD" recover t3 >/dev/null)
undo3=$(git -C "$tr" rev-parse team/tr/t3~1)
git -C "$tr" worktree add -q "$tmp/tr-f" team/tr/t3
git -C "$tmp/tr-f" reset -q --soft "$undo3"
git -C "$tmp/tr-f" commit -qm "t3 work, committed again"
out=$(cd "$tr" && bash "$BOARD" prune-harness --older-than 0)
check "prune-harness keeps the recovered worktree while its task is open" "[k['reason'] for k in d['kept'] if k['path'].endswith('agent-rc')]==['unique_commits'] and d['removable']==[]" "$out"
(cd "$tr" && bash "$BOARD" set t3 status=review "worktree=$tmp/tr-f" >/dev/null && bash "$BOARD" merge t3 >/dev/null)
out=$(cd "$tr" && bash "$BOARD" prune-harness --older-than 0)
check "prune-harness removes the recovered worktree once its task is done" "[r['path'].endswith('agent-rc') for r in d['removable']]==[True] and d['kept']==[]" "$out"
git -C "$hw" commit -q --allow-empty -m "extra"
out=$(cd "$tr" && bash "$BOARD" prune-harness --older-than 0)
check "a new commit in the recovered worktree brings the unique_commits rule back" "[k['reason'] for k in d['kept'] if k['path'].endswith('agent-rc')]==['unique_commits'] and d['removable']==[]" "$out"

# A worktree under an unreadable parent is not proven gone. recover changes nothing, even with --drop-missing.
# The permissions come back right after the call, and the EXIT trap restores them if the script stops first.
ur="$tmp/unreadable"
mkdir "$ur"
git -C "$tr" worktree add -q "$ur/wt" team/tr/t4
printf 'keep\n' > "$ur/wt/keep.txt"
chmod 000 "$ur"
out=$(cd "$tr" && bash "$BOARD" recover t4 --drop-missing || true)
chmod 755 "$ur"
check "recover leaves a worktree under an unreadable parent alone" "d['recovered'] is False and d['blocked'] is True and d['reason']=='directory_unreadable' and d['directory_missing'] is False" "$out"
case "$(git -C "$tr" worktree list --porcelain)" in *"/unreadable/wt"*) ;; *) echo "FAIL: recover dropped the registration of a worktree it could not read"; exit 1;; esac
[ -f "$ur/wt/keep.txt" ] && [ "$(git -C "$ur/wt" branch --show-current)" = "team/tr/t4" ] || { echo "FAIL: recover touched a worktree it could not read"; exit 1; }

# A stopped rebase in the lead checkout is the user's. merge reports it before the branch check.
sr="$tmp/leadrebase"
mkrepo "$sr"
(cd "$sr" && bash "$BOARD" init --slug sr < /dev/null >/dev/null && bash "$BOARD" add t1 --title "T1" --mode micro >/dev/null && bash "$BOARD" branch t1 >/dev/null)
git -C "$sr" worktree add -q "$tmp/sr-wt" team/sr/t1
printf 'one\n' > "$tmp/sr-wt/t1.txt" && git -C "$tmp/sr-wt" add t1.txt && git -C "$tmp/sr-wt" commit -qm "t1 adds a file"
(cd "$sr" && bash "$BOARD" set t1 status=review "worktree=$tmp/sr-wt" >/dev/null)
printf 'lead\n' > "$sr/a.txt" && git -C "$sr" commit -qam "lead edits a"
git -C "$sr" checkout -q -b other main && printf 'other\n' > "$sr/a.txt" && git -C "$sr" commit -qam "other edits a"
git -C "$sr" checkout -q feat/sr
git -C "$sr" rebase other >/dev/null 2>&1 || true
[ -z "$(git -C "$sr" branch --show-current)" ] || { echo "FAIL: the rebase did not stop"; exit 1; }
out=$(cd "$sr" && bash "$BOARD" merge t1 || true)
check "merge reports a stopped rebase in the lead checkout" "d['merged'] is False and d['conflict'] is False and d['blocked'] is True and d['reason']=='rebase_in_progress' and 'error' not in d" "$out"
[ -n "$(git -C "$sr" status --porcelain | grep '^UU')" ] || { echo "FAIL: merge touched the stopped rebase"; exit 1; }
git -C "$sr" rebase --abort >/dev/null 2>&1 || true

# A worktree whose directory is gone and whose rebase had stopped. git still holds the branch for it, so holder_of reads
# head-name from its admin directory. Without --drop-missing nothing changes. With it the registration goes.
mr="$tmp/missrebase"
mkrepo "$mr"
(cd "$mr" && bash "$BOARD" init --slug mr < /dev/null >/dev/null && bash "$BOARD" add t1 --title "T1" --mode micro >/dev/null && bash "$BOARD" branch t1 >/dev/null)
printf 'lead\n' > "$mr/a.txt" && git -C "$mr" commit -qam "lead edits a"
git -C "$mr" worktree add -q "$tmp/mr-wt" team/mr/t1
printf 'dev\n' > "$tmp/mr-wt/a.txt" && git -C "$tmp/mr-wt" commit -qam "t1 edits a"
git -C "$tmp/mr-wt" rebase feat/mr >/dev/null 2>&1 || true
[ -z "$(git -C "$tmp/mr-wt" branch --show-current)" ] || { echo "FAIL: the rebase did not stop"; exit 1; }
rm -rf "$tmp/mr-wt"
out=$(cd "$mr" && bash "$BOARD" recover t1 || true)
check "a missing directory with a stopped rebase is found and blocks without --drop-missing" "d['recovered'] is False and d['blocked'] is True and d['reason']=='directory_missing' and d['old_worktree'].endswith('mr-wt')" "$out"
if git -C "$mr" worktree add -q "$tmp/mr-new" team/mr/t1 2>/dev/null; then echo "FAIL: a blocked recover freed the branch"; exit 1; fi
out=$(cd "$mr" && bash "$BOARD" recover t1 --drop-missing || true)
check "a missing directory with a stopped rebase is dropped with --drop-missing" "d['recovered'] is True and d['directory_missing'] is True and d['blocked'] is False" "$out"
git -C "$mr" worktree add -q "$tmp/mr-new" team/mr/t1 || { echo "FAIL: the branch is still held"; exit 1; }

# Role tasks (product, qa) in their own repo and run, so no list that an earlier case asserts changes.
rl="$tmp/roles"
mkrepo "$rl"
mkrepo "$tmp/roles-api"
rb() { (cd "$rl" && bash "$BOARD" "$@"); }
rb init --slug roles < /dev/null >/dev/null
out=$(rb add pm1 --title "Rules" --mode product --model opus)
check "a product task gets the product- prefix" "d['agent']=='product-roles-pm1'" "$out"
out=$(rb add qa-cases --title "Cases" --mode qa)
check "a qa task gets the qa- prefix" "d['agent']=='qa-roles-qa-cases'" "$out"
out=$(rb add rs9 --title "Look" --mode research)
check "research keeps its prefix" "d['agent']=='research-roles-rs9'" "$out"
out=$(rb add dev0 --title "Edit" --mode micro)
check "micro keeps the dev- prefix" "d['agent']=='dev-roles-dev0'" "$out"

long_slug=$(printf 'a%.0s' $(seq 48))
long_id=$(printf 'i%.0s' $(seq 31))
rlong="$tmp/roles-long"
mkrepo "$rlong"
(cd "$rlong" && bash "$BOARD" init --slug "$long_slug" < /dev/null >/dev/null)
out=$(cd "$rlong" && bash "$BOARD" add "$long_id" --title "Long" --mode product)
check "a product name at the limit is 64 characters and ends with the id" "len(d['agent'])==64 and d['agent'].startswith('product-') and d['agent'].endswith('-$long_id')" "$out"
out=$(cd "$rlong" && bash "$BOARD" add "j${long_id#i}" --title "Long" --mode qa)
check "a qa name at the limit is 64 characters and ends with the id" "len(d['agent'])==64 and d['agent'].startswith('qa-') and d['agent'].endswith('-j${long_id#i}')" "$out"

out=$(rb branch pm1 || true)
check "a product task has no branch" "d['error']=='mode_has_no_branch'" "$out"
out=$(rb branch qa-cases || true)
check "a qa task has no branch" "d['error']=='mode_has_no_branch'" "$out"

rb repo api --path "$tmp/roles-api" >/dev/null
out=$(rb add pa --title "Rules in api" --mode product --repo api)
check "a product task may name another repo" "d['agent']=='product-roles-pa'" "$out"
out=$(rb add qa2 --title "Cases in api" --mode qa --repo api)
check "a qa task may name another repo" "d['agent']=='qa-roles-qa2'" "$out"
out=$(rb add q1 --title "Quick in api" --mode quick --repo api || true)
check "quick still stays in the session repo" "d['error']=='mode_not_for_other_repo'" "$out"
rb add mi1 --title "Micro in api" --mode micro --repo api >/dev/null
rb set mi1 status=in_progress >/dev/null
rb add mi2 --title "Second micro in api" --mode micro --repo api >/dev/null
out=$(rb ready)
check "role tasks in another repo are not held while a micro task runs there" "{'pa','qa2'} <= {t['id'] for t in d['ready']} and d['held']==['mi2']" "$out"

rb add dev1 --title "After the cases" --mode micro --deps qa-cases >/dev/null
out=$(rb ready)
check "a task that depends on a role is not ready before it" "'dev1' not in [t['id'] for t in d['ready']]" "$out"
rb set qa-cases status=done >/dev/null
out=$(rb ready)
check "it is ready once the role task is done" "'dev1' in [t['id'] for t in d['ready']]" "$out"

rb add qa-check1 --title "QA check: DoD-1" --mode qa --deps dev1 >/dev/null
rb set dev1 status=done >/dev/null
out=$(rb ready)
check "a QA check is ready once its dependency is done" "'qa-check1' in [t['id'] for t in d['ready']]" "$out"
rb add dv9 --title "Late task" --mode micro >/dev/null
rb set qa-check1 deps=dev1,dv9 >/dev/null
out=$(rb ready)
check "set deps= with a new task takes the QA check out of ready" "'qa-check1' not in [t['id'] for t in d['ready']]" "$out"
rb set dv9 status=done >/dev/null
out=$(rb ready)
check "the QA check is back when the new task is done" "'qa-check1' in [t['id'] for t in d['ready']]" "$out"

nog="$tmp/roles-nogit"
mkdir -p "$nog/work"
(cd "$nog/work" && HOME="$nog" bash "$BOARD" init --slug proof --kind poc < /dev/null >/dev/null)
out=$(cd "$nog/work" && HOME="$nog" bash "$BOARD" add pc1 --title "Rules" --mode product)
check "a poc run takes a product task" "d['agent']=='product-proof-pc1'" "$out"
out=$(cd "$nog/work" && HOME="$nog" bash "$BOARD" add qc1 --title "Cases" --mode qa)
check "a poc run takes a qa task" "d['agent']=='qa-proof-qc1'" "$out"

rb add qa-check2 --title "QA check: DoD-2" --mode qa >/dev/null
rb set qa-check2 status=in_progress >/dev/null
rb set qa-check2 status=review >/dev/null
rb set qa-check2 status=done >/dev/null
rdir=$(rb paths | python3 -c "import json,sys; print(json.load(sys.stdin)['run_dir'])")
out=$(bash "$(dirname "$BOARD")/role-numbers.sh" "$rdir")
check "role-numbers reads the log that board.sh wrote" "d['bad_lines']==0 and (lambda q: 'qa-check2' in q['task_time']['counted'] and 'qa-check2' in q['review_wait']['counted'] and 'qa-check2' not in q['task_time']['missing'] + q['review_wait']['missing'])([r for r in d['roles'] if r['role']=='QA'][0])" "$out"

echo "board-smoke: $pass passed"
