#!/usr/bin/env bash
# Smoke check for the bf:team front door: its plugin paths, the three sizes, the line limit, the pointers
# into lead.md, the catalog entry and the step up from tiny to solo against the real scripts.
#
# Usage: front-door-smoke.sh
# Output: one PASS/FAIL line per case. Exits non-zero on any failure. The tiny.md case fails until that
# file is merged.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
team=$root/skills/team
scripts=$root/skills/feature/scripts
skill=$team/SKILL.md
lead=$team/references/lead.md
roles=$team/references/role-briefs.md
command -v jq >/dev/null || { echo "FAIL jq is required"; exit 1; }
tmp=$(mktemp -d) || { echo "ABORT: cannot create a temp directory" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT
fails=0
eq() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got [$2], want [$3]"; fails=$((fails+1)); fi; }

# Case 1: every plugin path in SKILL.md and lead.md exists. tiny.md has its own case.
missing=""
for p in $(grep -ohE '\$\{CLAUDE_PLUGIN_ROOT\}/[A-Za-z0-9_./-]+' "$skill" "$lead" | sed 's|^\${CLAUDE_PLUGIN_ROOT}/||; s|[.]*$||' | sort -u); do
  [ "$p" = skills/team/references/tiny.md ] && continue
  [ -e "$root/$p" ] || missing="$missing $p"
done
eq "every plugin path in SKILL.md and lead.md exists" "${missing# }" ""

# Case 2: tiny.md exists.
eq "tiny.md exists" "$([ -f "$team/references/tiny.md" ] && echo yes || echo no)" yes

# Case 3: no reference file holds the ARGUMENTS placeholder.
eq "no reference file holds the ARGUMENTS placeholder" "$(grep -l '\$ARGUMENTS' "$team"/references/* | sed 's|.*/||' | paste -sd' ' -)" ""

# Case 4: SKILL.md holds the placeholder once, on its last line.
eq "ARGUMENTS appears once in SKILL.md, on its last line" \
  "$(grep -c '\$ARGUMENTS' "$skill")|$(tail -n 1 "$skill" | grep -c '\$ARGUMENTS')" "1|1"

# Case 5: SKILL.md names the four playbooks.
for s in bug-fix micro quick feature; do
  eq "SKILL.md names skills/$s/SKILL.md" "$(grep -c "skills/$s/SKILL.md" "$skill" | sed 's/^0$/none/; s/^[1-9].*/yes/')" yes
done

# Case 6: the size table has a row for each size.
for s in tiny solo team; do
  eq "the size table has a row for $s" "$(grep -cE "^ *\| \`$s\` \|" "$skill" | sed 's/^0$/none/; s/^[1-9].*/yes/')" yes
done

# Case 7: SKILL.md stays short.
eq "SKILL.md has 150 lines or fewer" "$([ "$(wc -l < "$skill" | tr -d ' ')" -le 150 ] && echo yes || echo no)" yes

# Case 8: lead.md is named only in the Team section, and at least once.
eq "lead.md is named only in the Team section" \
  "$(awk '/^## /{s=$0} /lead\.md/ && s!="## Team"' "$skill")|$(grep -c 'lead\.md' "$skill" | sed 's/^0$/none/; s/^[1-9].*/some/')" "|some"

# Case 9: lead.md has the resume row and the Phase 3 step for a solo run.
eq "lead.md has the resume row for a solo run" "$(grep -cE '^ *\| 0 \|.*Size check: solo' "$lead" | sed 's/^0$/none/; s/^[1-9].*/yes/')" yes
eq "lead.md has the Phase 3 step for a solo run" "$(grep -cE '^[0-9]+\. Add `- Size check: solo`' "$lead" | sed 's/^0$/none/; s/^[1-9].*/yes/')" yes

# Case 10: role-briefs.md points to lead.md for the lead steps.
eq "role-briefs.md has no SKILL.md pointer to a lead step" "$(grep -cE 'in `SKILL\.md`|^`SKILL\.md` says' "$roles")" 0

# Case 11: the catalog entry of team has a reason and the six team phrases.
entry=$(BF_SUGGEST_SKILLS_ROOT="$root/skills" bash -c ". '$root/hooks/skill-suggest-stop.sh'; suggest_catalog" 2>/dev/null | jq -c 'select(.name == "team")')
eq "the team catalog entry has a reason" "$(printf '%s' "$entry" | jq -r 'if (.reason // "") == "" then "empty" else "set" end')" set
for ph in "run this as a team" "team lead with developers" "split this across agents" "swarm this feature" "continue this branch as a team" "build a poc with a team"; do
  eq "the team catalog entry has the phrase '$ph'" "$(printf '%s' "$entry" | jq -r --arg p "$ph" '(.phrases // []) | index($p) | if . == null then "no" else "yes" end')" yes
done

# Case 12: the step up from tiny to solo.
# step_up <yes|no>: a scratch repo where tiny made new.txt and edited old.txt, and stray.txt is the user's.
# Prints the changed_files list, a bar, then the files of the commit.
step_up() {
  local repo
  repo=$(mktemp -d "$tmp/repo.XXXXXX")
  (
    export HOME=$tmp GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
    cd "$repo" || exit 1
    git init -q . && git checkout -qb main
    echo a > old.txt && git add old.txt && git commit -qm "chore: start"
    git checkout -qb feat/x
    echo b >> old.txt; echo new > new.txt; echo mine > stray.txt
    [ "$1" = no ] || git add -N -- new.txt
    paths=$(bash "$scripts/state-ops.sh" --init --slug x --idea x --mode quick | jq -r .paths.untracked_baseline)
    printf '%s|' "$(bash "$scripts/changed-packages.sh" | jq -r '.changed_files | sort | join(" ")')"
    bash "$scripts/finalize-git.sh" --commit-only --commit-msg "feat: x" --baseline "$paths" --leave-untracked >/dev/null 2>&1
    git show --name-only --format= HEAD | sort | paste -sd' ' -
  )
}
eq "step up: git add -N keeps the new file in the change, the user's stray file stays out" "$(step_up yes)" "new.txt old.txt|new.txt old.txt"
eq "step up: without git add -N the new file is lost" "$(step_up no)" "old.txt|old.txt"

[ "$fails" -eq 0 ]
