#!/usr/bin/env bash
# Task board for bf:team: run paths, tasks and their dependencies, task worktrees and merges.
# Usage:
#   board.sh init --slug <slug> [--kind feature|poc] [--branch current|new] < <idea file>
#                                              # creates the run or resumes it, with the idea text on stdin.
#                                              # A resumed run keeps its kind: a different --kind is kind_mismatch.
#                                              # Off the default branch, a new run needs --branch: work on the
#                                              # current branch, or cut feat/<slug> from the default branch.
#                                              # A poc run uses no git: no branches, and outside a repo the
#                                              # state goes under ~/.bf/team/.
#                                              # The run state is in the main checkout's .bf/team/, so every worktree
#                                              # finds the run. The board records the lead's checkout, the toplevel of
#                                              # the directory init ran in, which may be a linked worktree. root in the
#                                              # output is that checkout. Branch checks, checkouts, merges and dirty
#                                              # checks of the session repo run there. A board with no such field falls
#                                              # back to the main checkout. A resume from another checkout fails with
#                                              # wrong_checkout and names the recorded one, unless that directory is gone:
#                                              # then init adopts the current checkout. Any other command fails with
#                                              # lead_checkout_missing when it is gone, and with lead_checkout_unreadable when
#                                              # a stat error other than not-found hides it (nothing changes). A moved directory
#                                              # or an unmounted volume looks gone, so the lead asks the user before it runs
#                                              # init to adopt. No command removes, detaches or
#                                              # recovers the main checkout or the lead's checkout.
#                                              # When init adopts the current checkout, it drops the git registration of the
#                                              # recorded lead worktree, only that one and only when its directory is gone.
#                                              # Git would otherwise list it as the holder of the feature branch.
#   board.sh paths
#   board.sh step [<name>] [--ask <question>] [--from <session>]
#                                              # records the lead's current step and the open question, for the live page.
#                                              # A name (1 to 40 characters) makes that step the current one. --ask sets the
#                                              # open question, and --ask '' clears it. A step with no --ask keeps the open
#                                              # question. A call with neither a name nor --ask fails with bad_args. Line
#                                              # breaks in the name and the question become spaces. With --from <session>,
#                                              # --ask '' clears only a question that no other session set. A clear with no
#                                              # open question logs nothing. Output: {step, question, known}. known is false
#                                              # for a name that is not on the lists of the page, so a misspelling shows.
#                                              # It uses no git, so it works in a poc run outside a repo.
#   board.sh dashboard                          # starts or finds the live page of the team folder and prints
#                                              # {dashboard: {url, opened, reason}}. init does the same after it saved and
#                                              # logged. It works with no team run: the page then shows solo work, and the
#                                              # call makes .bf/team when it is missing. A failure gives an empty url and a
#                                              # reason, and the exit code stays 0. BF_TEAM_DASHBOARD=off, or a headless
#                                              # session, starts nothing and makes nothing. It logs nothing.
#   board.sh repo <name> --path <local checkout>   # another target repo: a lead worktree on feat/<slug> in the run folder,
#                                              # cut from that repo's default branch. Error no_default_branch: the repo
#                                              # has no origin/HEAD, main or master.
#   board.sh add <id> --title <title> --mode micro|quick|bug-fix|research|product|qa|poc [--deps a,b] [--model <m>] [--repo <name>]
#                                              # a task in another repo is micro, research, product or qa, and only micro
#                                              # makes a checkout: record it with set branch=<b> worktree=<path>
#                                              # agent is the planned name from add. assignee is the recorded holder,
#                                              # set later, and differs from agent after a re-spawn.
#   board.sh set <id> key=value...              # keys: status assignee model title deps worktree branch, and rework=+1 counts a rework
#   board.sh ready                              # todo tasks whose dependencies are done or dropped. Other-repo
#                                              # micro tasks come one at a time, and the rest are listed as held.
#   board.sh branch <id>                        # task branch team/<slug>/<id>, cut from the feature branch tip
#   board.sh diff <id>                          # writes the whole diff of the task branch against the feature branch to
#                                               # <reports_dir>/<id>.diff and prints {id, path, lines, files}. A diff printed
#                                               # in the shell can be cut without notice, and lines shows where the file ends.
#                                               # It changes no board state and writes no event.
#   board.sh merge <id>                         # merges the task branch into the feature branch, removes its worktree,
#                                               # deletes the task branch only when it removed the worktree, and sets the
#                                               # task status to done. When it removed the worktree and the worktree
#                                               # was a harness one (see prune-harness), it also deletes the harness
#                                               # branch worktree-agent-<x> with branch -d. A worktree it keeps is
#                                               # recorded for cleanup and loses its harness lock. The worktree is the
#                                               # recorded one (set worktree=), else the one that has the branch.
#                                               # merge output when git does not merge: {merged: false, conflict: true, files, detail}
#                                               # when unmerged files exist (the merge is aborted), otherwise
#                                               # {merged: false, conflict: false, blocked: true, detail}, for example local
#                                               # files the merge would overwrite. detail holds the tail of git's output.
#                                               # A blocked merge is not a conflict and not rework: nothing changed, and the task
#                                               # keeps its status.
#                                               # Before the branch check and before it runs git merge, merge checks the merge
#                                               # checkout for an unfinished merge, rebase, cherry-pick, revert or unmerged
#                                               # files. A stopped rebase leaves HEAD detached, so this check comes first.
#                                               # When it finds one it returns {blocked: true, reason: rebase_in_progress|
#                                               # merge_in_progress|unmerged_files, detail} and touches nothing. It never
#                                               # aborts an operation it did not start.
#                                               # It also refuses a task branch that holds a rescue commit of recover between
#                                               # the feature branch and the branch tip, not only at the tip. The commit
#                                               # subject starts with RESCUE_SUBJECT. It returns {merged: false, conflict:
#                                               # false, blocked: false, reason: rescue_commit, commits (oldest first),
#                                               # undo_to, detail} and changes nothing. undo_to is the parent of the oldest
#                                               # rescue commit. The task goes back to its developer, who runs
#                                               # git reset --soft <undo_to> and commits that work again with hooks on.
#   board.sh recover <id> [--drop-missing]      # frees a task branch that an old worktree still holds, so a new developer can
#                                               # check it out. For a code task in the session repo it finds the worktree that
#                                               # holds the branch, also one stopped in a rebase, and also one whose directory
#                                               # is gone (its rebase state is read from its admin directory). It commits the
#                                               # tracked and untracked, non-ignored files outside .bf/ as one rescue commit on
#                                               # the task branch with the subject RESCUE_SUBJECT plus the task id, then
#                                               # detaches that worktree's HEAD. Both git calls run with core.hooksPath=/dev/null,
#                                               # so no hook can block the rescue. The commit is not checked by hooks, so the
#                                               # developer undoes it with git reset --soft <undo_to> and commits the work
#                                               # again with hooks on, and merge refuses the branch while a rescue commit is
#                                               # on it. The reset can also fold real commits made after the oldest rescue
#                                               # commit into the staged changes, so the developer commits those again too.
#                                               # recover keeps the directory, so ignored files and the session log stay. It
#                                               # clears a board worktree that named it, and records the old worktree's path and
#                                               # detached HEAD on the task as recovered_worktree (see prune-harness).
#                                               # A nested git repo is not committed (it would become a gitlink) and is listed
#                                               # in left_out.
#                                               # When git lists the old worktree but os.stat says its directory is gone
#                                               # (only FileNotFoundError and NotADirectoryError count), nothing can be saved.
#                                               # The directory may be deleted, moved, or on a volume that is not mounted, and
#                                               # the path cannot tell which. Without --drop-missing recover returns blocked:
#                                               # true, reason directory_missing and changes nothing, so the lead can ask the
#                                               # user. With --drop-missing it unlocks and removes that one registration (never
#                                               # a repo-wide prune), which frees the branch, clears the board worktree when it
#                                               # named that path, logs the event, and returns recovered: true with
#                                               # directory_missing: true, wip_commit empty and no files. Any other stat error,
#                                               # such as an unreadable parent, returns blocked: true, reason
#                                               # directory_unreadable and changes nothing.
#                                               # Output: {recovered, blocked, reason, id, branch, repo, checkout, old_worktree,
#                                               # directory_missing, wip_commit (empty when nothing was saved), files, left_out,
#                                               # rescue_commits, undo_to}. For a code task rescue_commits (oldest first) and
#                                               # undo_to list every rescue commit between the feature branch and the task
#                                               # branch, also when this call saved nothing new, and in the no_old_worktree and
#                                               # directory_missing cases. undo_to is '' when there is none.
#                                               # It changes nothing, and logs nothing, in these cases: no worktree holds the
#                                               # branch (reason no_old_worktree), an other-repo task (reason other_repo, with
#                                               # the recorded checkout and branch to continue in), and blocked: true with
#                                               # reason rebase_in_progress, merge_in_progress, unmerged_files,
#                                               # held_by_lead_checkout (the main or lead checkout holds the branch),
#                                               # directory_missing, directory_unreadable or remove_failed (git could not drop
#                                               # the registration of a missing directory).
#   board.sh status                             # read-only, writes no event. A task in_progress, review or rework also
#                                               # gets live_worktree (the worktree that has its branch checked out, ''
#                                               # when none) and phase, phase_status, updated_at from
#                                               # state-ops.sh, run in <live_worktree>. Each is '' when the
#                                               # worktree is missing or state-ops.sh fails to read it. A hint only:
#                                               # the state can lag the real phase, so it never proves a developer
#                                               # is alive. skills/feature/scripts/state-ops.sh owns the file, its
#                                               # location and its keys.
#                                               # A task with a repo shows empty live fields, because its developer's
#                                               # state is not in a worktree that has the task branch.
#   board.sh cleanup                            # removes the worktrees of done and dropped tasks (never the main
#                                               # checkout) and deletes their merged task branches. Once every task is
#                                               # finished it also removes the lead worktrees of the other repos. It runs
#                                               # git worktree prune in the session repo and in each other repo.
#                                               # A worktree it keeps loses its harness lock. It deletes the harness
#                                               # branch of each worktree it removed, as merge does.
#   board.sh prune-harness [--apply] [--older-than <days>] [< <approved paths file>]
#                                               # harness worktrees under <main checkout>/.claude/worktrees/agent-*
#                                               # that an earlier run or session left behind. A dry run by default:
#                                               # it lists and changes nothing, and reads no stdin. A worktree is
#                                               # removable when it exists, is older than <days> (default 1, newest
#                                               # mtime of its git HEAD, index, logs/HEAD and of .bf/), has a clean
#                                               # tree apart from .bf/, has a HEAD that a branch other than
#                                               # worktree-agent-* or a remote branch contains, and is not recorded
#                                               # on the current board. Never the main checkout or the worktree it
#                                               # runs in. Ignored files do not block removal. Each removable entry
#                                               # lists the ignored files that a remove deletes: ignored (at most 20
#                                               # paths, sorted, none under .bf/) and ignored_count (the full number).
#                                               # A worktree that git lists but whose directory is gone is removable
#                                               # too, with missing: true, ignored [] and ignored_count 0. The age and
#                                               # clean-tree rules do not apply to it. The other rules do.
#                                               # --apply reads the approved worktree paths from stdin, one per line,
#                                               # blank lines ignored, and works without a run. The approved list is
#                                               # the only gate: --apply changes nothing outside it. It removes each
#                                               # approved worktree that still qualifies and deletes its harness
#                                               # branch with branch -d. For an approved missing entry it unlocks
#                                               # the path, runs git worktree remove on it, then deletes its branch.
#                                               # removable then lists only the entries that went. Every other path
#                                               # goes to kept, with a reason:
#                                               #   not_harness     an approved path that is not a harness worktree this command may touch:
#                                               #                   gone from git's list, the main checkout, or
#                                               #                   the worktree it runs in
#                                               #   recent          newer than <days>, or no sign of age could be read
#                                               #   dirty           changes outside .bf/, or git status failed
#                                               #   unique_commits  no other branch or remote branch holds its HEAD. The rule
#                                               #                   is skipped for the old worktree that recover
#                                               #                   detached, when that task is done, the path matches
#                                               #                   and its HEAD is still the recorded one.
#                                               #   on_board        the current board records it
#                                               #   remove_failed   git could not remove it. A failed remove leaves
#                                               #                   the worktree unlocked, and its branch stays.
#                                               #   not_approved    removable, but not on the approved list
# Event log: every command that changes state appends one JSON line to <run_dir>/events.jsonl, after it
# succeeded and saved. Read-only commands and failed commands write nothing. A command that
# succeeds always logs, including a set or branch that leaves a value as it was. Only the cases that
# return before changing anything log nothing: init asking for a branch choice, repo with created false,
# a merge conflict, a blocked merge, a merge refused for a rescue commit, a recover that changes nothing. Every line has these keys, null where unused:
#   ts       UTC time, ISO 8601 with a Z suffix
#   cmd      init, add, set, branch, merge, recover, repo, step, cleanup or prune-harness
#   id       the task id, or null
#   changes  init: {resumed, kind}. add: the new task. set: {field: [old, new]}, and rework gives [n, n+k] for k repeats of rework=+1.
#            recover: {worktree: [old, '']} when it cleared the recorded worktree, else {}.
#            step: {step, question, session}. step is the name or '', question is null when --ask was absent,
#            and session is --from, else CLAUDE_CODE_SESSION_ID, else ''.
#            branch: {branch: [old, new]}. merge: {status: [old, "done"]}. repo: {repo: name}.
#   result   the object the command printed, for merge, recover, repo, cleanup and prune-harness. For merge, cleanup
#            and prune-harness it carries harness_deleted (branch names) and harness_kept (branch and
#            git's refusal). prune-harness logs only with --apply, and only when a run exists.
# Output: one JSON object on stdout. Errors: {"error":...} and exit 1. A merge conflict is not an error,
# and neither is a blocked merge.
set -euo pipefail

idea=""
if [ "${1:-}" = "init" ]; then
  idea=$(cat)
fi

approved=""
if [ "${1:-}" = "prune-harness" ]; then
  for arg in "$@"; do
    if [ "$arg" = "--apply" ]; then
      approved=$(cat)
      break
    fi
  done
fi

TEAM_SCRIPTS="$(cd "$(dirname "$0")" && pwd)" BOARD_IDEA="$idea" BOARD_APPROVED="$approved" python3 -B - "$@" <<'PY'
import functools, json, os, re, stat, subprocess, sys, time
from datetime import datetime, timezone

sys.path.insert(0, os.environ['TEAM_SCRIPTS'])
from team_git import default_branch, github_remote

# Role modes write no code and get no branch. Each maps to the prefix of its agent name.
ROLE_PREFIXES = {'research': 'research-', 'product': 'product-', 'qa': 'qa-'}
MODES = ('micro', 'quick', 'bug-fix', *ROLE_PREFIXES, 'poc')
KINDS = ('feature', 'poc')
STATUSES = ('todo', 'in_progress', 'review', 'rework', 'done', 'dropped')
ACTIVE_STATUSES = ('in_progress', 'review', 'rework')
FINISHED_STATUSES = ('done', 'dropped')
SETTABLE = ('status', 'assignee', 'model', 'title', 'deps', 'worktree', 'branch')
OTHER_REPO_MODES = ('micro', *ROLE_PREFIXES)
# Subject of the rescue commit that recover makes. It is the only mark of that commit: merge refuses a task
# branch that still holds one, and recover writes the subject as this prefix, a space and the task id.
RESCUE_SUBJECT = 'WIP: unsaved work saved by board.sh recover, task'
STATE_OPS = os.path.join(os.environ['TEAM_SCRIPTS'], '..', '..', 'feature', 'scripts', 'state-ops.sh')


def emit(obj):
    print(json.dumps(obj))


def fail(code, detail=''):
    emit({'error': code, 'detail': detail})
    sys.exit(1)


def git(*args, cwd=None, check=True):
    r = subprocess.run(['git', *args], capture_output=True, text=True, cwd=cwd)
    if check and r.returncode != 0:
        fail('git_failed', 'git %s: %s' % (' '.join(args), r.stderr.strip()))
    return r


# ROOT is the main checkout, even when called from inside a task worktree. It holds the run state
# (.bf/team/), so every worktree finds the run. It is also the repo that git queries about worktrees
# and refs run in. The lead's checkout is another thing: the checkout the run was started in, which
# can be a linked worktree. LEAD is that checkout. Every branch check, checkout, merge and dirty check
# of the session repo runs there, never in ROOT. A board records it as lead_checkout. A board from
# before that field has none, and its lead is ROOT. TOP is the checkout the call itself runs in.
r = subprocess.run(['git', 'rev-parse', '--path-format=absolute', '--git-common-dir'],
                   capture_output=True, text=True)
IN_GIT = r.returncode == 0
ROOT = os.path.dirname(r.stdout.strip()) if IN_GIT else os.path.expanduser('~')
r = subprocess.run(['git', 'rev-parse', '--show-toplevel'], capture_output=True, text=True) if IN_GIT else None
TOP = r.stdout.strip() if r is not None and r.returncode == 0 else ROOT
LEAD = TOP if IN_GIT else ROOT
TEAM_DIR = os.path.join(ROOT, '.bf', 'team')
CURRENT = os.path.join(TEAM_DIR, 'current')


def lead_of(board):
    return board.get('lead_checkout') or ROOT


def dir_state(path):
    """'dir', 'gone' or 'unreadable'. Only FileNotFoundError and NotADirectoryError from os.stat prove that a
    directory is gone. A moved directory or an unmounted volume looks the same, which the caller cannot tell.
    Any other error, such as an unreadable parent, proves nothing, so it is 'unreadable' and nothing may change."""
    try:
        st = os.stat(path)
    except (FileNotFoundError, NotADirectoryError):
        return 'gone'
    except OSError:
        return 'unreadable'
    return 'dir' if stat.S_ISDIR(st.st_mode) else 'gone'


def paths(slug):
    run = os.path.join(TEAM_DIR, slug)
    return {'root': ROOT, 'run_dir': run, 'brief': os.path.join(run, 'brief.md'),
            'plan': os.path.join(run, 'plan.md'), 'board': os.path.join(run, 'board.json'),
            'reports_dir': os.path.join(run, 'reports')}


def set_lead(path):
    """The one place that assigns LEAD. Call it with the lead checkout of the run the command works on."""
    global LEAD
    LEAD = path


def find_run():
    """(paths, board) of the current run, or None when no run exists. It changes nothing.
    paths['root'] is the run's lead checkout."""
    if not os.path.exists(CURRENT):
        return None
    p = paths(open(CURRENT).read().strip())
    if not os.path.exists(p['board']):
        return None
    board = json.load(open(p['board']))
    p['root'] = lead_of(board)
    return p, board


def load():
    run = find_run()
    if run is None:
        fail('no_run', 'no run in %s. If a run exists, call board.sh from its lead checkout. Otherwise run board.sh init.' % TEAM_DIR)
    set_lead(run[0]['root'])
    state = dir_state(LEAD)
    if state == 'unreadable':
        fail('lead_checkout_unreadable', '%s cannot be read. Fix its permissions. Nothing was changed.' % LEAD)
    if state == 'gone':
        fail('lead_checkout_missing', '%s is gone. It may have been moved, or its volume is not mounted. Ask the user, then run board.sh init --slug %s from the checkout you work in to adopt the current one.' % (LEAD, run[1]['slug']))
    return run


def save(p, board):
    tmp = p['board'] + '.tmp'
    with open(tmp, 'w') as f:
        json.dump(board, f, indent=2)
    os.replace(tmp, p['board'])


def task(board, tid):
    for t in board['tasks']:
        if t['id'] == tid:
            return t
    fail('unknown_task', tid)


def flags(args):
    out, i = {}, 0
    while i < len(args):
        if not args[i].startswith('--') or i + 1 >= len(args):
            fail('bad_args', args[i])
        out[args[i][2:]] = args[i + 1]
        i += 2
    return out


def log_event(p, cmd, tid=None, changes=None, result=None):
    """Append one line to events.jsonl. One os.write on an O_APPEND descriptor keeps lines whole
    when two board.sh calls run at once, which a buffered file write does not promise."""
    line = json.dumps({'ts': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'), 'cmd': cmd,
                       'id': tid, 'changes': changes, 'result': result}) + '\n'
    fd = os.open(os.path.join(p['run_dir'], 'events.jsonl'), os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o644)
    try:
        os.write(fd, line.encode())
    finally:
        os.close(fd)


def agent_name(slug, tid, mode):
    """Name of the agent that runs a task, at most 64 characters. The slug gives way so the id stays whole."""
    prefix = ROLE_PREFIXES.get(mode, 'dev-')
    room = 64 - len(prefix) - len(tid) - 1
    cut = slug[:room].rstrip('-') if room > 0 else ''
    return prefix + (cut + '-' if cut else '') + tid


def feature_branch_name(slug):
    return 'feat/' + slug


def new_board(slug, kind, feature_branch, base, has_github, lead=''):
    board = {'slug': slug, 'kind': kind, 'idea': os.environ.get('BOARD_IDEA', ''),
             'created': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
             'feature_branch': feature_branch, 'default_branch': base,
             'has_github': has_github, 'tasks': []}
    if lead:
        board['lead_checkout'] = lead
    return board


def start_point(branch, cwd=ROOT):
    """Prefer the remote's copy: a local default branch is often behind it.

    Callers pass --no-track. Tracking writes .git/config, which a sandbox can block.
    """
    remote = 'origin/' + branch
    if git('rev-parse', '--verify', '--quiet', 'refs/remotes/' + remote, cwd=cwd, check=False).returncode == 0:
        return remote
    return branch


def summary(board):
    counts = {s: 0 for s in STATUSES}
    for t in board['tasks']:
        counts[t['status']] += 1
    return counts


def write_run(p, slug, board):
    os.makedirs(p['reports_dir'], exist_ok=True)
    save(p, board)
    with open(CURRENT, 'w') as fh:
        fh.write(slug + '\n')


def init_poc(p, slug, resumed):
    board = json.load(open(p['board'])) if resumed else new_board(slug, 'poc', '', '', False)
    write_run(p, slug, board)
    log_event(p, 'init', changes={'resumed': resumed, 'kind': 'poc'})
    emit(dict(p, slug=slug, kind='poc', resumed=resumed, counts=summary(board), dashboard=live_page()))


def no_git_for_poc(board):
    if board.get('kind') == 'poc':
        fail('poc_has_no_git', 'a poc run has no branches or merges')


def cmd_init(args):
    f = flags(args)
    slug = f.get('slug', '')
    if not re.match(r'^[a-z0-9][a-z0-9-]{0,48}$', slug):
        fail('bad_slug', slug)
    p = paths(slug)
    resumed = os.path.exists(p['board'])
    stored = json.load(open(p['board'])).get('kind', 'feature') if resumed else ''
    kind = stored or f.get('kind', 'feature')
    if kind not in KINDS:
        fail('bad_kind', kind)
    if resumed and f.get('kind', kind) != kind:
        fail('kind_mismatch', 'run %s is a %s run, not %s' % (slug, kind, f['kind']))
    if kind == 'poc':
        init_poc(p, slug, resumed)
        return
    if not IN_GIT:
        fail('not_a_git_repo', 'a feature run needs a git repo')
    # The lead's checkout is the one this call runs in. A resume must run in the checkout the board
    # recorded, unless that directory is gone: then the run adopts this one.
    set_lead(TOP)
    p['root'] = LEAD
    gone_lead = ''  # the recorded lead checkout that this resume replaces, whose directory is gone
    if resumed:
        board = json.load(open(p['board']))
        recorded = lead_of(board)
        board['lead_checkout'] = LEAD
        if os.path.realpath(recorded) != os.path.realpath(LEAD):
            state = dir_state(recorded)
            if state == 'unreadable':
                fail('lead_checkout_unreadable', '%s cannot be read. Fix its permissions. Nothing was changed.' % recorded)
            if state == 'dir':
                fail('wrong_checkout', 'run %s belongs to the checkout %s. Run init there.' % (slug, recorded))
            gone_lead = recorded
    current = git('branch', '--show-current', cwd=LEAD).stdout.strip()
    if not current:
        fail('detached_head', 'check out a branch first')
    if not resumed:
        base = default_branch(LEAD)
        choice = f.get('branch', '')
        if choice not in ('', 'current', 'new'):
            fail('bad_args', '--branch takes current or new')
        if current != base and not choice:
            emit({'needs_branch_choice': True, 'current_branch': current, 'default_branch': base})
            return
        feature = current if choice == 'current' else feature_branch_name(slug)
        board = new_board(slug, 'feature', feature, base, github_remote(LEAD), LEAD)
    feature = board['feature_branch']
    created_branch = False
    changed = git('status', '--porcelain', '--untracked-files=no', cwd=LEAD).stdout.splitlines()
    if current != feature:
        if changed:
            fail('dirty_tree', 'switching to %s needs a clean tree: %s' % (feature, ', '.join(l[3:] for l in changed)))
        exists = git('rev-parse', '--verify', '--quiet', 'refs/heads/' + feature, cwd=LEAD, check=False).returncode == 0
        if gone_lead:
            drop_registration(gone_lead)  # git still lists it as the holder of the feature branch
        if exists:
            git('checkout', feature, cwd=LEAD)
        else:
            git('checkout', '--no-track', '-b', feature, start_point(board['default_branch'] or current, LEAD), cwd=LEAD)
        created_branch = not exists
    write_run(p, slug, board)
    dirty = bool(changed)
    log_event(p, 'init', changes={'resumed': resumed, 'kind': 'feature'})
    emit(dict(p, slug=slug, kind='feature', resumed=resumed, feature_branch=feature,
              default_branch=board['default_branch'], has_github=board['has_github'],
              created_branch=created_branch, dirty=dirty, counts=summary(board), dashboard=live_page()))


def live_page():
    """Start or find the live page. A fault here must never break the command that called it."""
    try:
        import dashboard
        return dashboard.start(TEAM_DIR, dict(os.environ))
    except Exception as e:
        return {'url': '', 'opened': False, 'reason': 'could not start the page server: %s' % e}


def cmd_dashboard(args):
    if find_run():
        load()
    elif IN_GIT:  # solo work has no run. The folder is made as init makes it, but not when nothing may start
        try:
            import dashboard
            if not dashboard.disabled(os.environ)[0]:
                os.makedirs(TEAM_DIR, exist_ok=True)
        except Exception:
            pass  # live_page reports a broken dashboard.py
    emit({'dashboard': live_page()})


def cmd_step(args):
    name = args[0] if args and not args[0].startswith('--') else ''
    f = flags(args[1:] if name else args)
    one = lambda v: re.sub(r'[\r\n]+', ' ', v).strip()
    name = one(name)
    if (not name and 'ask' not in f) or len(name) > 40 or set(f) - {'ask', 'from'}:
        fail('bad_args', 'step <name, 1 to 40 characters> [--ask <question>] [--from <session>]')
    p, board = load()
    try:
        import dashboard
    except Exception as e:
        fail('dashboard_unreadable', str(e))
    question, asked_in = dashboard.open_question(dashboard.events(p['run_dir']))
    session = os.environ.get('CLAUDE_CODE_SESSION_ID', '')
    ask = one(f['ask']) if 'ask' in f else None
    if ask == '' and not name:
        other = f.get('from') and asked_in and f['from'] != asked_in
        if not question or other:
            emit({'step': '', 'question': question, 'known': True})
            return
    log_event(p, 'step', changes={'step': name, 'question': ask, 'session': f.get('from') or session})
    known = not name or name in dashboard.KNOWN or name in dashboard.POC
    emit({'step': name, 'question': question if ask is None else ask, 'known': known})


def cmd_paths(args):
    p, board = load()
    emit(dict(p, slug=board['slug'], kind=board.get('kind', 'feature'), feature_branch=board['feature_branch'],
              default_branch=board['default_branch'], has_github=board['has_github']))


def cmd_add(args):
    if not args:
        fail('bad_args', 'add <id>')
    tid, f = args[0], flags(args[1:])
    # The 31-character id limit keeps agent_name within its 64-character cap. Check agent_name if you widen it.
    if not re.match(r'^[A-Za-z0-9][A-Za-z0-9-]{0,30}$', tid):
        fail('bad_id', tid)
    p, board = load()
    if any(t['id'] == tid for t in board['tasks']):
        fail('duplicate_task', tid)
    mode = f.get('mode', '')
    if mode not in MODES:
        fail('bad_mode', mode)
    if not f.get('title'):
        fail('bad_args', '--title is required')
    deps = [d for d in f.get('deps', '').split(',') if d]
    for d in deps:
        task(board, d)
    repo = f.get('repo', '')
    if repo:
        if repo not in board.get('repos', {}):
            fail('unknown_repo', repo)
        if mode not in OTHER_REPO_MODES:
            fail('mode_not_for_other_repo', '%s runs only in the session repo' % mode)
    new = {'id': tid, 'title': f['title'], 'mode': mode, 'deps': deps, 'repo': repo,
           'agent': agent_name(board['slug'], tid, mode),
           'model': f.get('model', 'sonnet'), 'status': 'todo', 'assignee': '',
           'rework': 0, 'branch': '', 'worktree': ''}
    board['tasks'].append(new)
    save(p, board)
    log_event(p, 'add', tid, new)
    emit({'added': tid, 'agent': new['agent'], 'counts': summary(board)})


def cmd_set(args):
    if len(args) < 2:
        fail('bad_args', 'set <id> key=value...')
    p, board = load()
    t = task(board, args[0])
    changes = {}
    for kv in args[1:]:
        key, sep, value = kv.partition('=')
        if key == 'rework' and value == '+1':
            changes['rework'] = [changes['rework'][0] if 'rework' in changes else t['rework'], t['rework'] + 1]
            t['rework'] += 1
            continue
        if not sep or key not in SETTABLE:
            fail('bad_key', kv)
        if key == 'status' and value not in STATUSES:
            fail('bad_status', value)
        if key == 'deps':
            value = [d for d in value.split(',') if d]
            for d in value:
                task(board, d)
        changes[key] = [changes[key][0] if key in changes else t.get(key), value]
        t[key] = value
    save(p, board)
    log_event(p, 'set', t['id'], changes)
    emit({'task': t})


def cmd_ready(args):
    p, board = load()
    finished = {t['id'] for t in board['tasks'] if t['status'] in FINISHED_STATUSES}
    active = [t for t in board['tasks'] if t['status'] in ACTIVE_STATUSES]
    ready = [t for t in board['tasks'] if t['status'] == 'todo' and all(d in finished for d in t['deps'])]
    # An other-repo micro task keeps its state in the session repo's one build-state.json,
    # so two at once would overwrite each other: hand out one, and none while one is active.
    other_busy = any(t.get('repo') and t['mode'] == 'micro' for t in active)
    held, kept = [], []
    for t in ready:
        if t.get('repo') and t['mode'] == 'micro':
            if other_busy:
                held.append(t['id'])
                continue
            other_busy = True
        kept.append(t)
    emit({'ready': kept, 'held': held, 'running': len(active), 'counts': summary(board)})


def cmd_repo(args):
    if not args:
        fail('bad_args', 'repo <name> --path <checkout>')
    name, f = args[0], flags(args[1:])
    if not re.match(r'^[a-z0-9][a-z0-9._-]{0,40}$', name):
        fail('bad_repo_name', name)
    p, board = load()
    no_git_for_poc(board)
    repos = board.setdefault('repos', {})
    if name in repos and os.path.isdir(repos[name]['worktree']):
        emit(dict(repos[name], name=name, created=False))
        return
    r = subprocess.run(['git', 'rev-parse', '--show-toplevel'], cwd=f.get('path', ''),
                       capture_output=True, text=True) if os.path.isdir(f.get('path', '')) else None
    if not r or r.returncode != 0:
        fail('not_a_git_repo', f.get('path', ''))
    src = r.stdout.strip()
    if main_checkout(src) == main_checkout(ROOT):
        fail('session_repo', 'tasks in the session repo need no --repo')
    feature = feature_branch_name(board['slug'])
    wt = os.path.join(p['run_dir'], 'repos', name)
    has_branch = git('rev-parse', '--verify', '--quiet', 'refs/heads/' + feature, cwd=src, check=False).returncode == 0
    if has_branch:
        git('worktree', 'add', wt, feature, cwd=src)
    else:
        base = default_branch(src)
        if not base:
            fail('no_default_branch', '%s has no origin/HEAD, main or master. Run git remote set-head origin -a, or create a local main or master branch.' % src)
        git('worktree', 'add', '--no-track', '-b', feature, wt, start_point(base, src), cwd=src)
    repos[name] = {'path': src, 'worktree': wt, 'feature_branch': feature}
    save(p, board)
    out = dict(repos[name], name=name, created=True)
    log_event(p, 'repo', changes={'repo': name}, result=out)
    emit(out)


def merge_home(board, t):
    """Where a task merges: the lead's checkout, or the lead worktree of the task's repo."""
    if t.get('repo'):
        r = board['repos'][t['repo']]
        return r['worktree'], r['feature_branch']
    return LEAD, board['feature_branch']


def cmd_branch(args):
    if not args:
        fail('bad_args', 'branch <id>')
    p, board = load()
    no_git_for_poc(board)
    t = task(board, args[0])
    if t['mode'] == 'poc' or t['mode'] in ROLE_PREFIXES:
        fail('mode_has_no_branch', t['mode'])
    if t.get('repo'):
        fail('other_repo_task', 'micro makes the checkout with target-worktree.sh; record it with set branch= worktree=')
    branch = 'team/%s/%s' % (board['slug'], t['id'])
    if git('rev-parse', '--verify', '--quiet', 'refs/heads/' + branch, cwd=LEAD, check=False).returncode != 0:
        git('branch', branch, board['feature_branch'], cwd=LEAD)
    old_branch, t['branch'] = t['branch'], branch
    save(p, board)
    log_event(p, 'branch', t['id'], {'branch': [old_branch, branch]})
    emit({'id': t['id'], 'branch': branch, 'base': board['feature_branch']})


def is_leftover_path(path):
    """True for a path under .bf/, where session files live."""
    path = path.rstrip('/')
    return path == '.bf' or path.startswith('.bf/')


def is_leftover(line):
    """A porcelain status line for a session file under .bf/."""
    return is_leftover_path(line[3:])


def list_worktrees(repo):
    """The entries of git worktree list --porcelain, as dicts with path, head and branch."""
    out = git('worktree', 'list', '--porcelain', cwd=repo, check=False).stdout
    entries = []
    for line in out.splitlines():
        if line.startswith('worktree '):
            entries.append({'path': line[len('worktree '):], 'head': '', 'branch': ''})
        elif entries and line.startswith('HEAD '):
            entries[-1]['head'] = line[len('HEAD '):]
        elif entries and line.startswith('branch '):
            entries[-1]['branch'] = line[len('branch '):]
    return entries


def main_checkout(repo):
    """Real path of the main checkout of the repo that holds the directory repo."""
    return _main_checkout(os.path.realpath(repo))


@functools.lru_cache(maxsize=None)
def _main_checkout(real_repo):
    """main_checkout, cached per real repo path: it runs git worktree list, and prune-harness asks often."""
    entries = list_worktrees(real_repo)
    return os.path.realpath(entries[0]['path'] if entries else real_repo)


def unlock_and_remove(path, cwd):
    """Drop git's registration of the worktree at path, whose directory is gone. Git refuses to remove a
    locked worktree, so unlock first. Returns True when git dropped it."""
    git('worktree', 'unlock', path, cwd=cwd, check=False)
    return git('worktree', 'remove', path, cwd=cwd, check=False).returncode == 0


def drop_registration(path):
    """Drop git's registration of the one worktree at path, when its directory is gone. Returns True when git
    dropped it. It never runs a repo-wide git worktree prune, and it never touches the main checkout or a
    directory that exists or cannot be read."""
    if dir_state(path) != 'gone' or os.path.realpath(path) == main_checkout(LEAD):
        return False
    real = os.path.realpath(path)
    if not any(os.path.realpath(e['path']) == real for e in list_worktrees(LEAD)):
        return False
    return unlock_and_remove(path, LEAD)


@functools.lru_cache(maxsize=None)
def harness_dir(repo):
    """Real path of <main checkout>/.claude/worktrees, where the harness puts its worktrees."""
    return os.path.realpath(os.path.join(main_checkout(repo), '.claude', 'worktrees'))


HARNESS_BRANCH_PREFIX = 'worktree-agent-'


def is_harness_branch(ref):
    """True for a harness branch, given as a name or as refs/heads/<name>."""
    return ref.startswith(HARNESS_BRANCH_PREFIX) or ref.startswith('refs/heads/' + HARNESS_BRANCH_PREFIX)


def harness_branch(path, repo):
    """The branch the harness cut for the worktree at path, or '' when path is not one of its worktrees.
    The harness puts worktrees in <main checkout>/.claude/worktrees/agent-<x> on branch worktree-agent-<x>.
    Both sides go through realpath: a temp dir can be a symlink, as /var is on macOS."""
    path = path.rstrip('/')
    parent = os.path.realpath(os.path.dirname(path))
    name = os.path.basename(path)
    if parent == harness_dir(repo) and re.match(r'^agent-.+$', name):
        return HARNESS_BRANCH_PREFIX + name[len('agent-'):]
    return ''


def delete_harness_branch(path, home, deleted, kept):
    """After the worktree at path is removed: delete its harness branch, if it has one.
    Never -D. A refusal goes to kept with git's message, and the branch stays."""
    branch = harness_branch(path, home)
    if not branch or git('rev-parse', '--verify', '--quiet', 'refs/heads/' + branch, cwd=home, check=False).returncode != 0:
        return
    r = git('branch', '-d', branch, cwd=home, check=False)
    if r.returncode == 0:
        deleted.append(branch)
    else:
        kept.append({'branch': branch, 'detail': r.stderr.strip()[-300:]})


def is_protected(path, repo):
    """True for the main checkout of the repo that holds the directory repo, and for the lead's checkout.
    No command removes, detaches or recovers either one."""
    real = os.path.realpath(path)
    return real == main_checkout(repo) or real == os.path.realpath(LEAD)


def worktree_of(branch, cwd):
    """The worktree that has the branch checked out, or '' when none has. The main checkout and the lead's
    checkout never count."""
    for entry in list_worktrees(cwd):
        if entry['branch'] == 'refs/heads/' + branch and not is_protected(entry['path'], cwd):
            return entry['path']
    return ''


def nothing_to_remove(path, cwd):
    """True for a path with no worktree to remove: unset, gone, the main checkout or the lead's checkout."""
    return not path or not os.path.isdir(path) or is_protected(path, cwd)


def retire_worktree(path, home, deleted, kept):
    """Remove the worktree at path and, once it is gone, delete its harness branch.
    Returns 'absent' when there was no worktree, 'removed' when it went, 'kept' when it stayed.
    Only 'removed' touches the harness branch. A refusal to delete the branch goes to kept.
    The harness locks the worktrees it creates, so unlock before removing.
    A bf skill leaves its session files under .bf/, and they block a plain remove. Only that
    leftover justifies --force: any other change keeps the worktree for a person to look at.
    Ignored files never block a plain remove, so the status call does not list them."""
    if nothing_to_remove(path, home):
        return 'absent'
    git('worktree', 'unlock', path, cwd=home, check=False)
    lines = git('status', '--porcelain', cwd=path, check=False).stdout.splitlines()
    only_leftovers = all(is_leftover(l) for l in lines)
    args = ['worktree', 'remove'] + (['--force'] if lines and only_leftovers else []) + [path]
    if git(*args, cwd=home, check=False).returncode != 0:
        return 'kept'
    delete_harness_branch(path, home, deleted, kept)
    return 'removed'


def rescue_commits(home, feature, branch):
    """(rescue commits between feature and branch, oldest first, and the undo target). The undo target is
    the parent of the oldest one, or '' when there is none. A rescue commit is not always the branch tip,
    so the developer resets to the undo target and never counts back from HEAD."""
    lines = git('log', '--reverse', '--format=%H %s', '%s..%s' % (feature, branch), cwd=home, check=False).stdout.splitlines()
    shas = [l.split(' ', 1)[0] for l in lines if l.split(' ', 1)[-1].startswith(RESCUE_SUBJECT)]
    undo = git('rev-parse', shas[0] + '^', cwd=home, check=False).stdout.strip() if shas else ''
    return shas, undo


def cmd_diff(args):
    if not args:
        fail('bad_args', 'diff <id>')
    p, board = load()
    no_git_for_poc(board)
    t = task(board, args[0])
    if not t['branch']:
        fail('no_branch', t['id'])
    home, feature = merge_home(board, t)
    span = '%s...%s' % (feature, t['branch'])
    path = os.path.join(p['reports_dir'], t['id'] + '.diff')
    git('diff', '--no-ext-diff', '--no-color', '--output=' + path, span, cwd=home)
    names = git('diff', '--name-only', '-z', span, cwd=home).stdout
    with open(path, 'rb') as fh:
        lines = sum(1 for _ in fh)
    emit({'id': t['id'], 'path': path, 'lines': lines, 'files': [f for f in names.split('\0') if f]})


def cmd_merge(args):
    if not args:
        fail('bad_args', 'merge <id>')
    p, board = load()
    no_git_for_poc(board)
    t = task(board, args[0])
    if not t['branch']:
        fail('no_branch', t['id'])
    home, feature = merge_home(board, t)
    # An unfinished operation is not ours. It runs before the branch check, because a stopped rebase leaves
    # HEAD detached. Abort only a merge that this call starts, never one that was already under way, and
    # change nothing.
    why = unfinished_operation(home)
    if why:
        emit({'merged': False, 'conflict': False, 'blocked': True, 'reason': why,
              'detail': 'the checkout %s has an unfinished operation (%s). Finish or abort it yourself, then merge again.' % (home, why)})
        return
    current = git('branch', '--show-current', cwd=home).stdout.strip()
    if current != feature:
        fail('wrong_branch', '%s is on %s, not %s' % (home, current, feature))
    # A rescue commit of recover holds work that no hook checked, and the push would publish it. The task
    # goes back to its developer, who commits that work again. This is neither a conflict nor a block.
    rescue, undo_to = rescue_commits(home, feature, t['branch'])
    if rescue:
        emit({'merged': False, 'conflict': False, 'blocked': False, 'reason': 'rescue_commit',
              'commits': rescue, 'undo_to': undo_to,
              'detail': 'task branch %s still holds the rescue commit of board.sh recover. Send the task back to its developer to run git reset --soft %s, then commit the work again with hooks on.' % (t['branch'], undo_to)})
        return
    r = git('merge', '--no-ff', '-m', 'Merge task %s: %s' % (t['id'], t['title']), t['branch'], cwd=home, check=False)
    if r.returncode != 0:
        # -z keeps a path with spaces whole. Only unmerged files make a conflict: git also refuses a merge
        # that would overwrite local files, and then no merge is under way and nothing needs an abort.
        unmerged = [f for f in git('diff', '--name-only', '-z', '--diff-filter=U', cwd=home, check=False).stdout.split('\0') if f]
        if git('rev-parse', '-q', '--verify', 'MERGE_HEAD', cwd=home, check=False).returncode == 0:
            git('merge', '--abort', cwd=home, check=False)  # this merge is ours: the check above found none before it
        detail = (r.stderr + r.stdout).strip()[-600:]
        if unmerged:
            emit({'merged': False, 'conflict': True, 'files': unmerged, 'detail': detail})
        else:
            emit({'merged': False, 'conflict': False, 'blocked': True, 'detail': detail})
        return
    head = git('rev-parse', 'HEAD', cwd=home).stdout.strip()
    wt = t['worktree'] or worktree_of(t['branch'], home)
    harness_deleted, harness_kept = [], []
    kept = wt if retire_worktree(wt, home, harness_deleted, harness_kept) == 'kept' else ''
    t['worktree'] = wt  # a kept worktree stays on the board, so cleanup retries it
    if not kept:
        git('branch', '-d', t['branch'], cwd=home, check=False)
    old_status, t['status'] = t['status'], 'done'
    save(p, board)
    out = {'merged': True, 'repo': t.get('repo', ''), 'commit': head, 'worktree_kept': kept,
           'harness_deleted': harness_deleted, 'harness_kept': harness_kept, 'counts': summary(board)}
    log_event(p, 'merge', t['id'], {'status': [old_status, 'done']}, out)
    emit(out)


def git_path(wt, name):
    """Absolute path of the git-private file or directory name of the worktree wt."""
    return git('rev-parse', '--path-format=absolute', '--git-path', name, cwd=wt, check=False).stdout.strip()


def admin_dir(path, repo):
    """The admin directory of the linked worktree at path, under <git common dir>/worktrees/, found by the
    gitdir file in it. It stays when the worktree directory is gone. '' when there is none."""
    common = git('rev-parse', '--path-format=absolute', '--git-common-dir', cwd=repo).stdout.strip()
    base, real = os.path.join(common, 'worktrees'), os.path.realpath(path)
    for name in os.listdir(base) if os.path.isdir(base) else []:
        try:
            gitdir = open(os.path.join(base, name, 'gitdir')).read().strip()
        except OSError:
            continue
        if os.path.realpath(os.path.dirname(gitdir)) == real:
            return os.path.join(base, name)
    return ''


def holder_of(branch, repo):
    """The worktree that holds the branch, or ''. Unlike worktree_of it also finds the main checkout and the
    lead's checkout, and a worktree whose rebase of the branch stopped: its HEAD is detached, so
    git worktree list shows no branch for it, but git still refuses to check the branch out elsewhere.
    When the directory is gone, the head-name file of the rebase is read from the admin directory."""
    ref = 'refs/heads/' + branch
    for entry in list_worktrees(repo):
        if entry['branch'] == ref:
            return entry['path']
        if not entry['branch']:
            here = dir_state(entry['path']) == 'dir'
            admin = '' if here else admin_dir(entry['path'], repo)
            for d in ('rebase-merge', 'rebase-apply') if here or admin else ():
                head_name = os.path.join(git_path(entry['path'], d) if here else os.path.join(admin, d), 'head-name')
                if os.path.isfile(head_name) and open(head_name).read().strip() == ref:
                    return entry['path']
    return ''


def unfinished_operation(wt):
    """'rebase_in_progress', 'merge_in_progress', 'unmerged_files', or '' for a worktree that is safe to commit in."""
    if any(os.path.exists(git_path(wt, d)) for d in ('rebase-merge', 'rebase-apply')):
        return 'rebase_in_progress'
    if any(os.path.exists(git_path(wt, n)) for n in ('MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD')):
        return 'merge_in_progress'
    if git('diff', '--name-only', '-z', '--diff-filter=U', cwd=wt, check=False).stdout.strip('\0'):
        return 'unmerged_files'
    return ''


def cmd_recover(args):
    drop_missing = '--drop-missing' in args
    args = [a for a in args if a != '--drop-missing']
    if len(args) != 1:
        fail('bad_args', 'recover <id> [--drop-missing]')
    p, board = load()
    no_git_for_poc(board)
    t = task(board, args[0])
    out = {'id': t['id'], 'recovered': False, 'blocked': False, 'reason': '', 'repo': t.get('repo', ''),
           'branch': t['branch'], 'checkout': '', 'old_worktree': '', 'directory_missing': False,
           'wip_commit': '', 'files': [], 'left_out': []}
    if t.get('repo'):
        emit(dict(out, reason='other_repo', checkout=t['worktree']))  # its checkout is not in the session repo
        return
    changes = recover_code(p, board, t, out, drop_missing)
    # The rescue commits are listed in every result for a code task, also when this call saved nothing new.
    out['rescue_commits'], out['undo_to'] = rescue_commits(LEAD, board['feature_branch'], t['branch'])
    if changes is not None:
        log_event(p, 'recover', t['id'], changes, out)
    emit(out)


def recover_code(p, board, t, out, drop_missing):
    """Frees the task branch of a code task and fills out. Returns the board changes to log, or None when
    the call changed nothing."""
    old = holder_of(t['branch'], LEAD) if t['branch'] else ''
    if not old:
        out.update(reason='no_old_worktree')
        return None
    out['old_worktree'] = old
    if is_protected(old, LEAD):
        out.update(blocked=True, reason='held_by_lead_checkout')
        return None
    state = dir_state(old)
    if state == 'unreadable':
        out.update(blocked=True, reason='directory_unreadable')
        return None
    if state == 'gone':
        # Git lists the worktree but its directory is gone. It may be deleted, moved, or on a volume that is
        # not mounted, and the path cannot tell which. Without --drop-missing nothing changes, so the lead can
        # ask the user first. With it, drop only that one registration, which frees the branch.
        out['directory_missing'] = True
        if not drop_missing:
            out.update(blocked=True, reason='directory_missing')
            return None
        if not drop_registration(old):
            out.update(blocked=True, reason='remove_failed')
            return None
        changes = {}
        if t['worktree'] and os.path.realpath(t['worktree']) == os.path.realpath(old):
            changes['worktree'] = [t['worktree'], '']
            t['worktree'] = ''
            save(p, board)
        out.update(recovered=True)
        return changes
    why = unfinished_operation(old)
    if why:
        out.update(blocked=True, reason=why)
        return None
    # The files to save: tracked edits and untracked, non-ignored files outside .bf/. A nested git repo
    # shows as one directory entry. git add would stage it as a gitlink, so it is left out and listed.
    st = git('status', '--porcelain', '-z', '--untracked-files=all', cwd=old, check=False)
    found = [(code, path) for code, path in status_paths(st.stdout) if not is_leftover_path(path)]
    files = sorted({path for code, path in found if not path.endswith('/')})
    out['left_out'] = sorted({path for code, path in found if path.endswith('/')})
    # A staged deletion is already in the index, and git add can fail on its path. A file created again has
    # its own untracked entry.
    to_add = sorted({path for code, path in found if code != 'D ' and not path.endswith('/')})
    if files:
        git('reset', '-q', '--', '.bf', cwd=old, check=False)  # a staged session file stays out of the commit
        saved = git('add', '-A', '--', *to_add, cwd=old, check=False) if to_add else None
        # Changes can cancel out, such as a file added and then deleted. Then there is nothing to commit.
        staged = git('diff', '--cached', '--quiet', cwd=old, check=False).returncode != 0
        if staged and (saved is None or saved.returncode == 0):
            # core.hooksPath=/dev/null skips every hook, pre-commit and prepare-commit-msg included, because
            # a hook must not block the rescue. --no-verify skips only two of them.
            saved = git('-c', 'core.hooksPath=/dev/null', 'commit', '-q', '-m', '%s %s' % (RESCUE_SUBJECT, t['id']),
                        cwd=old, check=False)
        if saved is not None and saved.returncode != 0:
            fail('recover_failed', 'could not save the work in %s: %s' % (old, (saved.stderr + saved.stdout).strip()[-400:]))
        if staged:
            out['wip_commit'] = git('rev-parse', 'HEAD', cwd=old).stdout.strip()
            out['files'] = files
    # No hooks here either: a failing post-checkout hook would fail the detach after the commit.
    git('-c', 'core.hooksPath=/dev/null', 'checkout', '-q', '--detach', cwd=old)  # frees the branch. The directory, ignored files and session log stay.
    changes = {}
    if t['worktree'] and os.path.realpath(t['worktree']) == os.path.realpath(old):
        changes['worktree'] = [t['worktree'], '']
        t['worktree'] = ''
    # prune-harness skips its unique_commits rule for this worktree once the task is done and the HEAD is
    # still this one. The rescue commit stays reachable only from here after the developer undid it.
    t['recovered_worktree'] = {'path': old, 'head': git('rev-parse', 'HEAD', cwd=old).stdout.strip()}
    save(p, board)
    out['recovered'] = True
    return changes


def live_state(board, t):
    """live_worktree, phase, phase_status and updated_at of a running task. Empty strings when unknown."""
    live = {'live_worktree': '', 'phase': '', 'phase_status': '', 'updated_at': ''}
    if t.get('repo') or not t.get('branch'):
        return live
    try:
        live['live_worktree'] = worktree_of(t['branch'], merge_home(board, t)[0])
        if not live['live_worktree']:
            return live
        r = subprocess.run(['bash', STATE_OPS], capture_output=True, text=True, cwd=live['live_worktree'])
        state = json.loads(r.stdout) if r.returncode == 0 else {}
        for key in ('phase', 'phase_status', 'updated_at'):
            live[key] = state[key] if isinstance(state.get(key), str) else ''
    except (OSError, ValueError, AttributeError, KeyError):
        pass
    return live


def cmd_status(args):
    p, board = load()
    emit({'slug': board['slug'], 'kind': board.get('kind', 'feature'), 'feature_branch': board['feature_branch'], 'counts': summary(board),
          'repos': board.get('repos', {}),
          'tasks': [dict({k: t[k] for k in ('id', 'title', 'mode', 'status', 'deps', 'rework', 'assignee')},
                         repo=t.get('repo', ''), agent=t.get('agent', ''),
                         **(live_state(board, t) if t['status'] in ACTIVE_STATUSES else {})) for t in board['tasks']]})


def cleanup_home(board, t):
    """merge_home, but the repo's own checkout once its lead worktree is gone after an earlier cleanup."""
    home = merge_home(board, t)[0]
    return home if os.path.isdir(home) else board['repos'][t['repo']]['path']


def cmd_cleanup(args):
    p, board = load()
    removed, kept, harness_deleted, harness_kept = [], [], [], []
    for t in board['tasks']:
        home = cleanup_home(board, t)
        if nothing_to_remove(t['worktree'], home):
            continue  # reported neither removed nor kept
        if t['status'] in FINISHED_STATUSES and \
                retire_worktree(t['worktree'], home, harness_deleted, harness_kept) == 'removed':
            removed.append(t['worktree'])
        else:
            kept.append(t['worktree'])
    for t in board['tasks']:
        if t['status'] == 'done' and t['branch'] and t['worktree'] not in kept:
            git('branch', '-d', t['branch'], cwd=cleanup_home(board, t), check=False)
    if IN_GIT:
        git('worktree', 'prune', cwd=ROOT, check=False)
    finished = all(t['status'] in FINISHED_STATUSES for t in board['tasks'])
    for r in board.get('repos', {}).values():
        # The lead's worktree goes once no task can merge into it; its branch keeps the work.
        if finished and os.path.isdir(r['worktree']):
            if git('worktree', 'remove', r['worktree'], cwd=r['path'], check=False).returncode == 0:
                removed.append(r['worktree'])
            else:
                kept.append(r['worktree'])
        git('worktree', 'prune', cwd=r['path'], check=False)
    out = {'removed': removed, 'kept': kept, 'harness_deleted': harness_deleted, 'harness_kept': harness_kept}
    log_event(p, 'cleanup', result=out)
    emit(out)


def board_worktrees(board):
    """Real paths of the worktrees a board records, empty when board is None (no run exists)."""
    if board is None:
        return set()
    recorded = [t.get('worktree', '') for t in board['tasks']]
    recorded += [r.get('worktree', '') for r in board.get('repos', {}).values()]
    return {os.path.realpath(w) for w in recorded if w}


def newest_mtime(wt):
    """The newest sign of life in a worktree, as a time stamp, or None when nothing could be read.
    This is the newest mtime of the admin dir files HEAD, index and logs/HEAD (a commit, checkout or
    git write changes them) and of every file and directory under <wt>/.bf/ (a live session that only
    writes its session log changes none of the git files, and the clean rule ignores .bf/)."""
    files = []
    try:
        gitdir = [l for l in open(os.path.join(wt, '.git')).read().splitlines() if l.startswith('gitdir:')][0]
        admin = gitdir[len('gitdir:'):].strip()
        if not os.path.isabs(admin):
            admin = os.path.join(wt, admin)  # worktree.useRelativePaths writes a path relative to the worktree
        files += [os.path.join(admin, n) for n in ('HEAD', 'index', os.path.join('logs', 'HEAD'))]
    except (OSError, IndexError):
        pass
    bf = os.path.join(wt, '.bf')
    for top, dirs, names in os.walk(bf):
        files += [top] + [os.path.join(top, n) for n in dirs + names]
    times = []
    for f in files:
        try:
            times.append(os.lstat(f).st_mtime)
        except OSError:
            pass
    return max(times) if times else None


def prune_args(args):
    apply, days, i = False, 1.0, 0
    while i < len(args):
        if args[i] == '--apply':
            apply = True
            i += 1
        elif args[i] == '--older-than' and i + 1 < len(args):
            try:
                days = float(args[i + 1])
            except ValueError:
                fail('bad_args', '--older-than takes a number of days: ' + args[i + 1])
            if not days >= 0 or days == float('inf'):
                fail('bad_args', '--older-than takes a number of days: ' + args[i + 1])
            i += 2
        else:
            fail('bad_args', args[i])
    return apply, days


def status_paths(out):
    """(code, path) for each entry of git status --porcelain -z output. A rename or copy entry
    (R or C in either status column) is followed by its source path, which is skipped."""
    fields = out.split('\0')
    entries, i = [], 0
    while i < len(fields) and fields[i]:
        entries.append((fields[i][:2], fields[i][3:]))
        i += 2 if 'R' in fields[i][:2] or 'C' in fields[i][:2] else 1
    return entries


def finished_recoveries(board):
    """{(real path, HEAD)} of the old worktrees that recover detached for a task that is now done."""
    if board is None:
        return set()
    return {(os.path.realpath(t['recovered_worktree']['path']), t['recovered_worktree']['head'])
            for t in board['tasks'] if t['status'] == 'done' and t.get('recovered_worktree')}


def prune_verdict(entry, days, on_board, recovered=frozenset()):
    """(reason, ignored). The reason to keep a harness worktree, or '' when it can go. ignored is
    the sorted list of the ignored paths outside .bf/ that a remove would delete. The age check runs
    first, before any git command touches the worktree, so a live one is not disturbed.
    A worktree whose directory is gone has no age, tree or ignored files to check: it goes
    straight to the commit and board rules. A worktree in recovered is skipped by the unique_commits
    rule only: its rescue commit was committed again by the developer, and the task is done. The
    dirty, recent and approval rules still apply."""
    wt = entry['path']
    ignored = []
    state = dir_state(wt)
    if state == 'unreadable':
        return 'recent', []  # no sign of age could be read
    if state == 'dir':
        newest = newest_mtime(wt)
        if newest is None or time.time() - newest < days * 86400:
            return 'recent', []
        # --no-optional-locks: a plain status can rewrite the index, and a dry run must change nothing.
        st = git('--no-optional-locks', 'status', '--porcelain', '-z', '--ignored=matching', cwd=wt, check=False)
        entries = status_paths(st.stdout) if st.returncode == 0 else []
        if st.returncode != 0 or not all(is_leftover_path(p) for c, p in entries if c != '!!'):
            return 'dirty', []
        ignored = sorted(p for c, p in entries if c == '!!' and not is_leftover_path(p))
    # Other harness branches do not vouch for the commit: two stale worktrees on one unique commit
    # would keep each other's work alive and then lose it together.
    refs = git('for-each-ref', '--contains', entry['head'], '--format=%(refname)', 'refs/heads', 'refs/remotes',
               cwd=ROOT, check=False)
    if (os.path.realpath(wt), entry['head']) not in recovered and \
            (not entry['head'] or refs.returncode != 0 or not [r for r in refs.stdout.split() if not is_harness_branch(r)]):
        return 'unique_commits', []
    if os.path.realpath(wt) in on_board:
        return 'on_board', []
    return '', ignored


def approved_paths():
    """Real path -> path as written, for each line of the approved list that --apply read from stdin."""
    lines = [l.strip() for l in os.environ.get('BOARD_APPROVED', '').splitlines() if l.strip()]
    return {os.path.realpath(l): l for l in lines}


def retire_missing(path, deleted, harness_kept):
    """Drop the registration of an approved worktree whose directory is gone, then delete its harness branch.
    Returns True when git dropped the registration. A failed remove leaves the worktree unlocked."""
    if not unlock_and_remove(path, ROOT):
        return False
    delete_harness_branch(path, ROOT, deleted, harness_kept)
    return True


def apply_prune(items, approved, kept):
    """Remove the removable items that are on the approved list, and send every other one to kept.
    Returns (items that went, harness_deleted, harness_kept)."""
    gone, deleted, harness_kept = [], [], []
    for item in items:
        if os.path.realpath(item['path']) not in approved:
            kept.append({'path': item['path'], 'reason': 'not_approved'})
            continue
        if item['missing']:
            went = retire_missing(item['path'], deleted, harness_kept)
        else:
            went = retire_worktree(item['path'], ROOT, deleted, harness_kept) != 'kept'
        if went:
            gone.append(item)
        else:
            kept.append({'path': item['path'], 'reason': 'remove_failed'})
    return gone, deleted, harness_kept


def cmd_prune_harness(args):
    apply, days = prune_args(args)
    if not IN_GIT:
        fail('not_a_git_repo', 'prune-harness needs a git repo')
    here = os.path.realpath(os.getcwd())
    run = find_run()  # not load(): it fails without a run, and prune-harness works without one
    on_board = board_worktrees(run[1] if run else None)
    recovered = finished_recoveries(run[1] if run else None)
    set_lead(run[0]['root'] if run else ROOT)
    scanned, removable, kept = set(), [], []
    for entry in list_worktrees(ROOT):
        wt = entry['path']
        branch = harness_branch(wt, ROOT)
        real = os.path.realpath(wt)
        if not branch or is_protected(wt, ROOT) or here == real or here.startswith(real + os.sep):
            continue
        scanned.add(real)
        reason, ignored = prune_verdict(entry, days, on_board, recovered)
        if reason:
            kept.append({'path': wt, 'reason': reason})
        else:
            exists = git('rev-parse', '--verify', '--quiet', 'refs/heads/' + branch, cwd=ROOT, check=False)
            removable.append({'path': wt, 'branch': branch if exists.returncode == 0 else '',
                              'missing': dir_state(wt) == 'gone', 'ignored': ignored[:20], 'ignored_count': len(ignored)})
    removed, harness_deleted, harness_kept = [], [], []
    if apply:
        approved = approved_paths()
        removable, harness_deleted, harness_kept = apply_prune(removable, approved, kept)
        removed = [item['path'] for item in removable]
        kept += [{'path': orig, 'reason': 'not_harness'} for real, orig in approved.items() if real not in scanned]
    out = {'applied': apply, 'older_than_days': int(days) if days == int(days) else days,
           'removable': removable, 'removed': removed, 'kept': kept,
           'harness_deleted': harness_deleted, 'harness_kept': harness_kept}
    if apply and run:
        log_event(run[0], 'prune-harness', result=out)
    emit(out)


COMMANDS = {'init': cmd_init, 'paths': cmd_paths, 'step': cmd_step, 'dashboard': cmd_dashboard, 'add': cmd_add, 'set': cmd_set, 'ready': cmd_ready,
            'branch': cmd_branch, 'repo': cmd_repo, 'diff': cmd_diff, 'merge': cmd_merge, 'recover': cmd_recover, 'status': cmd_status, 'cleanup': cmd_cleanup,
            'prune-harness': cmd_prune_harness}
argv = sys.argv[1:]
if not argv or argv[0] not in COMMANDS:
    fail('bad_command', argv[0] if argv else '')
COMMANDS[argv[0]](argv[1:])
PY
