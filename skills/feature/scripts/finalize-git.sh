#!/usr/bin/env bash
# finalize-git.sh — Stage, commit, push, and open a PR.
# Replaces ~6 individual model-directed git/gh bash calls in Phase 6.
# Usage:
#   bash finalize-git.sh \
#     --commit-msg "<message>" \
#     --pr-title "<title>" \
#     --pr-body-file <path> \
#     [--commit-only | --push-only] \
#     [--baseline <file>] \
#     [--add <path>]... \
#     [--leave-untracked] \
#     [--closes-issue <n>] \
#     [--jira-url <url>]
#
# --pr-body-file names a file that holds the PR body. Write it with the Write tool, so no shell parses the
# text: backticks and a line that matches a heredoc terminator stay literal. --pr-body "<text>" passes the
# body as one shell argument instead. Pass one of the two, not both.
#
# Stages tracked edits and deletions anywhere in the repo, the untracked files named with --add,
# and .bf/conventions/. --baseline names the NUL-delimited list of files that were untracked when
# the session started (state-ops.sh paths.untracked_baseline). Untracked files not in it were made
# during the session and are staged too. Without --baseline, every untracked file needs --add.
# --add takes paths relative to the current directory or absolute. It skips paths under .bf/.
# session-untracked.sh owns which untracked files count (nested repos are never staged).
# Skips the commit step if there are no uncommitted changes.
# Outputs the PR URL on stdout.
# With no PR, it opens one from --pr-title and the body. When the branch already has an OPEN PR, it
# leaves that PR's title and body alone and posts the body (with the Jira line) as a PR comment,
# unless the PR body or a comment already holds that text. --closes-issue then appends only
# "Closes #<n>" to the PR body, and only when the body has no closing line for that issue.
#
# --commit-only skips the PR check, stages and commits as usual, then exits 0 before the push.
# --pr-title and the body are optional with it, and no PR URL is printed.
#
# --push-only stages nothing and commits nothing. It skips the untracked-file check (exit 3), so the
# user's uncommitted files stay out of the push. It still runs the PR check, the push and the PR step.
# --commit-msg is not required with it. It cannot be combined with --commit-only, --add, --baseline or
# --leave-untracked (exit 1). Commit any files the caller owns first, by explicit path
# (git add -- <paths>, then git commit -m <msg> -- <paths>).
#
# Exit codes and recovery. This header is the one place that defines them. Show the stderr to the
# user, follow the recovery, then rerun.
# Exit 1: an argument is invalid (including a --push-only mix named above), the --pr-body-file is missing or empty, or an --add path is missing, ignored, or outside the repo.
#   These exit 1 cases come before staging: nothing is staged. Drop the bad path and rerun.
#   Any other exit 1 is git's own error after staging (a failing pre-commit hook) or after the
#   commit (a rejected push). Read the stderr.
# Exit 3: untracked files outside .bf/ that are neither named with --add nor new since the
#   baseline. Nothing is staged or pushed. The list goes to stderr. Ask which of them belong to the
#   change (one question), then rerun with --add for those, plus --leave-untracked when any remain.
#   An autonomous run reruns with --leave-untracked: a file that was there before the session never
#   goes into the commit unasked.
# Exit 4: the branch has a PR that is MERGED or CLOSED, and the PR's head is in this branch's
#   history. A push would never reach the base branch. A PR from an older branch that reused the
#   name does not count, with one limit: when that old PR was merged with a merge commit and the
#   new branch started from the updated base, its head is in the history and git cannot tell the
#   two cases apart. The result is exit 4 on a legitimate new branch. The printed rebase then moves
#   this branch's own commits onto a new branch off the base, which is safe. Follow it and rerun.
#   Nothing is staged or pushed. For MERGED, stderr prints the commands that move only the
#   post-merge commits onto a new branch off the base. For CLOSED, it says to reopen
#   the PR (gh pr reopen) or start a new branch from HEAD.
# Exit 5: gh could not read the PR state, for example on an auth failure. Nothing is staged or
#   pushed. Fix gh (gh auth status) and rerun.
# Exit 6: the commit and the push are done, but the PR step failed. That step is the PR lookup
#   after the push, gh pr create, or the read, comment and body edit on an open PR. It also fails when the
#   PR became MERGED or CLOSED during the push. Do not create a new branch. Fix gh and rerun to open
#   or update the PR. After a MERGED or CLOSED exit 6, the rerun ends in exit 4: follow that recovery.

set -euo pipefail

COMMIT_MSG=""
PR_TITLE=""
PR_BODY=""
PR_BODY_FILE=""
CLOSES_ISSUE=""
JIRA_URL=""
ADD=()
BASELINE=""
LEAVE_UNTRACKED=0
COMMIT_ONLY=0
PUSH_ONLY=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --commit-msg)   COMMIT_MSG="$2";   shift 2 ;;
        --pr-title)     PR_TITLE="$2";     shift 2 ;;
        --pr-body)      PR_BODY="$2";      shift 2 ;;
        --pr-body-file) PR_BODY_FILE="$2"; shift 2 ;;
        --closes-issue) CLOSES_ISSUE="$2"; shift 2 ;;
        --jira-url)     JIRA_URL="$2";     shift 2 ;;
        --add)          ADD+=("$2");       shift 2 ;;
        --baseline)     BASELINE="$2";     shift 2 ;;
        --leave-untracked) LEAVE_UNTRACKED=1; shift ;;
        --commit-only)  COMMIT_ONLY=1;     shift ;;
        --push-only)    PUSH_ONLY=1;       shift ;;
        *) echo "Unknown argument: $1" >&2; exit 1 ;;
    esac
done

if [[ "$PUSH_ONLY" -eq 1 ]]; then
    if [[ "$COMMIT_ONLY" -eq 1 || ${#ADD[@]} -gt 0 || -n "$BASELINE" || "$LEAVE_UNTRACKED" -eq 1 ]]; then
        echo "Error: --push-only cannot be combined with --commit-only, --add, --baseline or --leave-untracked" >&2
        exit 1
    fi
fi

if [[ -n "$PR_BODY_FILE" ]]; then
    if [[ -n "$PR_BODY" ]]; then
        echo "Error: pass --pr-body or --pr-body-file, not both" >&2
        exit 1
    fi
    if [[ ! -s "$PR_BODY_FILE" ]]; then
        echo "Error: --pr-body-file is missing or empty: $PR_BODY_FILE" >&2
        exit 1
    fi
    PR_BODY=$(cat "$PR_BODY_FILE")
fi

REQUIRED=()
[[ "$PUSH_ONLY" -eq 1 ]] || REQUIRED+=(COMMIT_MSG)
[[ "$COMMIT_ONLY" -eq 1 ]] || REQUIRED+=(PR_TITLE PR_BODY)
for VAR in ${REQUIRED[@]+"${REQUIRED[@]}"}; do
    if [[ -z "${!VAR}" ]]; then
        FLAG=$(echo "$VAR" | tr '[:upper:]_' '[:lower:]-')
        [[ "$FLAG" != pr-body ]] || FLAG="pr-body-file (or --pr-body)"
        echo "Error: --${FLAG} is required" >&2
        exit 1
    fi
done

# The number goes into a grep pattern on the open-PR path.
if [[ -n "$CLOSES_ISSUE" && ! "$CLOSES_ISSUE" =~ ^[0-9]+$ ]]; then
    echo "Error: --closes-issue takes an issue number, got: $CLOSES_ISSUE" >&2
    exit 1
fi
CLOSES_LINE=""
[[ -z "$CLOSES_ISSUE" ]] || CLOSES_LINE="Closes #${CLOSES_ISSUE}"
JIRA_LINE=""
[[ -z "$JIRA_URL" ]] || JIRA_LINE="Jira: ${JIRA_URL}"
# GitHub ignores closing keywords in comments, so the closing line goes only into a PR body.
BODY="$PR_BODY"
[[ -z "$CLOSES_LINE" ]] || BODY="${BODY}"$'\n\n'"${CLOSES_LINE}"
[[ -z "$JIRA_LINE" ]] || BODY="${BODY}"$'\n\n'"${JIRA_LINE}"
COMMENT="$PR_BODY"
[[ -z "$JIRA_LINE" ]] || COMMENT="${COMMENT}"$'\n\n'"${JIRA_LINE}"

SESSION_UNTRACKED="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/session-untracked.sh"
ROOT=$(git rev-parse --show-toplevel)
PREFIX=$(git rev-parse --show-prefix)

# git ls-files prints repo-relative paths, so every --add value is made repo-relative before the
# comparison. The parent is resolved physically because the toplevel git prints is physical
# (/var and /private/var differ on macOS).
repo_relative() {
    local p="$1" dir
    if [[ "$p" == /* ]]; then
        dir=$(cd "$(dirname "$p")" 2>/dev/null && pwd -P) && p="$dir/$(basename "$p")"
        [[ "$p" == "$ROOT"/* ]] && p="${p#"$ROOT"/}"
    else
        p="$PREFIX${p#./}"
    fi
    printf '%s' "$p"
}
NAMED=()
for A in ${ADD[@]+"${ADD[@]}"}; do
    A=$(repo_relative "$A")
    if [[ "$A" == .bf || "$A" == .bf/* ]]; then
        echo "Note: skipping --add $A: .bf/ holds workflow artifacts (.bf/conventions/ is staged on its own)." >&2
        continue
    fi
    NAMED+=("$A")
done
cd "$ROOT"

# gh pr view exits 1 both for "no PR" and for a failed call, so it cannot tell them apart.
# gh pr list exits 0 with no output when the branch has no PR. It prints one line per PR, open
# ones first.
pr_lookup() {
    gh pr list --head "$(git rev-parse --abbrev-ref HEAD)" --state all --json state,url,headRefOid,baseRefName \
        -q '(map(select(.state == "OPEN")) + map(select(.state != "OPEN")))[] | [.state, .url, .headRefOid, .baseRefName] | join(" ")'
}

# Prints the first PR that belongs to this branch, or nothing. A MERGED or CLOSED PR belongs to it
# only when its head is in this branch's history. Otherwise it came from an older branch that
# reused the name.
pick_pr() {
    local lines state url head base
    lines=$(pr_lookup) || return 1
    while read -r state url head base; do
        [[ -n "$state" ]] || continue
        if [[ "$state" == OPEN ]] || git merge-base --is-ancestor "$head" HEAD 2>/dev/null; then
            printf '%s %s %s %s' "$state" "$url" "$head" "$base"
            return 0
        fi
    done <<<"$lines"
}

PR_INFO=""
if [[ "$COMMIT_ONLY" -eq 0 ]]; then
    if ! PR_INFO=$(pick_pr); then
        echo "Error: could not read the PR state for this branch. Nothing was staged or pushed. Check gh (gh auth status) and rerun." >&2
        exit 5
    fi
fi
read -r PR_STATE PR_URL PR_HEAD PR_BASE <<<"$PR_INFO" || true
# A squash or rebase merge leaves the PR's commits out of the base's history, so a branch from
# HEAD would ship them again. Only the commits after the merged head move onto the base.
if [[ "$PR_STATE" == MERGED ]]; then
    {
        echo "Error: the PR for this branch is MERGED ($PR_URL). Nothing was staged or pushed."
        echo "Move the commits made after the merge, and any uncommitted edits, to a new branch off the base, then rerun:"
        echo "  git fetch origin $PR_BASE"
        echo "  git checkout -b $(git rev-parse --abbrev-ref HEAD)-followup"
        echo "  git rebase --autostash --onto origin/$PR_BASE $PR_HEAD"
    } >&2
    exit 4
fi
if [[ "$PR_STATE" == CLOSED ]]; then
    echo "Error: the PR for this branch is CLOSED without a merge ($PR_URL). Nothing was staged or pushed. Reopen it (gh pr reopen), or start a new branch from HEAD, then rerun." >&2
    exit 4
fi

# in_list <path> <entry>...: succeeds when path is an entry or lies under a directory entry.
in_list() {
    local f="$1" a; shift
    for a in "$@"; do
        [[ "$f" == "$a" || "$f" == "${a%/}/"* ]] && return 0
    done
    return 1
}

# stage_and_commit: the untracked check, staging and the commit. It exits 3 on a stray untracked
# file and 1 when a named file cannot be staged. --push-only skips it.
stage_and_commit() {
    if [[ -n "$BASELINE" && ! -f "$BASELINE" ]]; then
        echo "Note: baseline $BASELINE not found; every untracked file needs --add." >&2
        BASELINE=""
    fi
    NEW=()
    if [[ -n "$BASELINE" ]]; then
        while IFS= read -r -d '' F; do NEW+=("$F"); done < <(bash "$SESSION_UNTRACKED" --baseline "$BASELINE" 2>/dev/null)
    fi

    # .bf/ holds workflow artifacts, never part of the change, except .bf/conventions/ (the project
    # convention tier, which is shared through the repo). An exclude pathspec cannot be re-included,
    # so that tier is staged on its own.
    STAGE=(${NAMED[@]+"${NAMED[@]}"})
    STRAY=()
    while IFS= read -r -d '' F; do
        in_list "$F" ${NAMED[@]+"${NAMED[@]}"} && continue
        if in_list "$F" ${NEW[@]+"${NEW[@]}"}; then
            STAGE+=("$F")
        else
            STRAY+=("$F")
        fi
    done < <(bash "$SESSION_UNTRACKED")
    if [[ ${#STRAY[@]} -gt 0 && "$LEAVE_UNTRACKED" -eq 0 ]]; then
        {
            echo "Error: untracked files that are not part of the change:"
            printf '  %s\n' "${STRAY[@]}"
            echo "Pass --add <path> for each file that belongs to the change, or --leave-untracked to commit without them."
        } >&2
        exit 3
    fi

    if [[ ${#STAGE[@]} -gt 0 ]] && ! git add --dry-run -- "${STAGE[@]}" >/dev/null; then
        echo "Error: cannot stage the files above; nothing was staged." >&2
        exit 1
    fi
    git add -u -- . ':!.bf'
    [[ ${#STAGE[@]} -eq 0 ]] || git add -- "${STAGE[@]}"
    [[ -z "$(git status --porcelain -- .bf/conventions)" ]] || git add -A -- .bf/conventions
    if [[ -n "$(git diff --cached --name-only)" ]]; then
        git commit -m "$COMMIT_MSG"
    fi
}
if [[ "$PUSH_ONLY" -eq 0 ]]; then
    stage_and_commit
fi
[[ "$COMMIT_ONLY" -eq 0 ]] || exit 0

git push -u origin HEAD

pushed_pr_failed() {
    echo "Error: the branch is pushed, but the PR step failed: $1. Check gh (gh auth status), then rerun or open the PR by hand." >&2
    exit 6
}
# A PR can be opened or merged while the push runs, so the comment-or-create choice uses a fresh read.
PR_INFO=$(pick_pr) || pushed_pr_failed "could not read the PR state"
read -r PR_STATE PR_URL _ <<<"$PR_INFO" || true
case "$PR_STATE" in
    OPEN)
        # A follow-up run must not erase the PR description, so its summary goes in a comment.
        PR_VIEW=$(gh pr view "$PR_URL" --json body,comments) || pushed_pr_failed "could not read the PR"
        if [[ -n "$CLOSES_LINE" ]]; then
            OLD_BODY=$(jq -r '.body // ""' <<<"$PR_VIEW") || pushed_pr_failed "could not read the PR body"
            if ! grep -qiE "(^|[^[:alnum:]_])(close[sd]?|fix(e[sd])?|resolve[sd]?):? +#${CLOSES_ISSUE}([^0-9]|\$)" <<<"$OLD_BODY"; then
                gh pr edit "$PR_URL" --body "${OLD_BODY}"$'\n\n'"${CLOSES_LINE}" >/dev/null \
                    || pushed_pr_failed "gh pr edit failed"
            fi
        fi
        # A resume or a rerun after exit 6 repeats this step, so a summary already on the PR is not posted again.
        POSTED=$(jq -r --arg c "$COMMENT" --arg b "$BODY" 'def t: sub("\\s+$"; ""); ($c | t) as $c | ($b | t) as $b
            | any(([.body // ""] + [.comments[].body]) | .[]; t as $x | $x == $c or $x == $b)' <<<"$PR_VIEW") \
            || pushed_pr_failed "could not read the PR comments"
        if [[ "$POSTED" != true ]]; then
            gh pr comment "$PR_URL" --body "$COMMENT" >/dev/null || pushed_pr_failed "gh pr comment failed"
        fi ;;
    "")
        PR_URL=$(gh pr create --title "$PR_TITLE" --body "$BODY") || pushed_pr_failed "gh pr create failed" ;;
    *)
        pushed_pr_failed "the PR for this branch became $PR_STATE ($PR_URL)" ;;
esac
echo "$PR_URL"
