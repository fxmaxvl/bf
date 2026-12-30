#!/usr/bin/env python3
"""Live page for bf:team runs and for solo work. It changes nothing that it reads.
A team run is read from its run folder in .bf/team. Solo work (micro, quick, full and bug-fix with no team)
is read from build-state.json and the session logs in .bf/sessions of every checkout of the repo, and from
the commits of each checkout. board.sh imports this module, so no code runs at import. Python 3.9, standard library only.
Usage: dashboard.py serve <team_dir> [port]"""
import fcntl
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)  # Python leaves it out when PYTHONSAFEPATH is set
from team_git import default_base  # noqa: E402

CODE_MODES = ('micro', 'quick', 'bug-fix', 'poc')
ACTIVE = ('in_progress', 'review', 'rework')
FINISHED = ('done', 'dropped')
KNOWN = ['Interview', 'Goal and done list', 'Plan', 'Build', 'Complexity review', 'Pull request',
         'PR review', 'Retrospective', 'Report']
POC = ['Interview', 'Goal and done list', 'Plan', 'Build', 'Smoke run', 'Retrospective', 'Report']
PR_STEPS = ('Pull request', 'PR review')
EARLY = ('Interview', 'Goal and done list', 'Plan')
SOLO_CHAIN = {'quick': ['Scope', 'Research', 'Plan', 'Build', 'Tests', 'Code review', 'Push and PR'],
              'full': ['Brainstorm', 'Design review', 'Research', 'Plan', 'Build', 'Tests', 'Code review', 'Push and PR'],
              'micro': ['Clarify', 'Build', 'Tests', 'Code review', 'Push and PR']}
SOLO_PHASE = {'refine': 'Scope', 'clarify': 'Clarify', 'brainstorm': 'Brainstorm', 'review-design': 'Design review',
              'research': 'Research', 'plan': 'Plan', 'execute': 'Build', 'verify': 'Tests', 'review-impl': 'Code review',
              'finalize': 'Push and PR'}
BUG_BLOCKS = [('Investigate', 'Hypotheses'), ('Diagnose', 'Root Cause'), ('Design', 'Solutions'), ('Plan', 'Plan'),
              ('Build', 'Execution'), ('Similar bugs', 'Siblings')]
SOLO_ASK, SOLO_ANSWER, SOLO_HOURS, LOG_MAX = 'Your OK is needed in the chat.', 'Your answer is needed in the chat.', 12, 60
SOLO_WAIT = {'awaiting_approval': SOLO_ASK, 'waiting_answer': SOLO_ANSWER}
SOLO_MARGIN = 1800  # seconds that solo work must be newer than a live team run, or than the solo entry shown, to replace it
TEAM_BRANCH = re.compile(r'team/[^/]+/[^/]+\Z')  # the branch of a team developer
LIVE_TTL = 10
REOPEN_AFTER = 75
IDLE_LIMIT, OVER_LIMIT = 14400.0, 1800.0
PAGE = os.path.join(HERE, '..', 'assets', 'dashboard.html')
CSP = ("default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; "
       "connect-src 'self'; frame-ancestors 'none'")
STATE_LOCK = threading.Lock()
_live_cache = {}


def text(path):
    try:
        with open(path, encoding='utf-8') as f:
            return f.read()
    except (OSError, UnicodeDecodeError):
        return ''


def load(path):
    try:
        return json.loads(text(path))
    except ValueError:
        return None


def git(*args, cwd):
    try:
        r = subprocess.run(['git', '--no-optional-locks', '-C', cwd] + list(args),
                           capture_output=True, text=True, timeout=5)
        return r.stdout if r.returncode == 0 else ''
    except (OSError, subprocess.TimeoutExpired):
        return ''


def section(md, title):
    m = re.search(r'^## %s[^\n]*\n(.*?)(?=^## |\Z)' % re.escape(title), md, re.S | re.M)
    return m.group(1).strip() if m else ''


def run_mode(brief):
    """'finished', 'solo' or 'team'. Finished wins over solo. The last size line decides solo.
    This is a team run that the lead sized as solo. It is not the solo work that has no team run."""
    if re.search(r'^- Run: finished', brief, re.M):
        return 'finished'
    sizes = re.findall(r'^- Size check: ([^\n]*)', brief, re.M)
    if sizes and re.match(r'solo\b|/bf:', sizes[-1]):
        return 'solo'
    return 'team'


def events(d):
    out = []
    for line in text(os.path.join(d, 'events.jsonl')).splitlines():
        try:
            e = json.loads(line)
        except ValueError:
            continue
        if isinstance(e, dict) and isinstance(e.get('ts'), str) and isinstance(e.get('cmd'), str) \
                and isinstance(e.get('changes') or {}, dict):
            out.append(e)
    return out


def runs(team_dir):
    out = []
    if os.path.isdir(team_dir):
        for name in os.listdir(team_dir):
            d = os.path.join(team_dir, name)
            board = load(os.path.join(d, 'board.json')) if os.path.isfile(os.path.join(d, 'board.json')) else None
            if not isinstance(board, dict) or not isinstance(board.get('tasks', []), list):
                continue
            log = events(d)
            tasks = [t for t in board.get('tasks', []) if isinstance(t, dict)]
            out.append({'name': name, 'last': log[-1]['ts'] if log else '',
                        'open': any(t.get('status') not in FINISHED for t in tasks),
                        'finished': run_mode(text(os.path.join(d, 'brief.md'))) == 'finished'})
    # Runs with open tasks come first, and the newest one first in each group.
    out.sort(key=lambda r: r['last'], reverse=True)
    return sorted(out, key=lambda r: not r['open'])


def worktrees(root):
    found, path = {}, None
    for line in git('worktree', 'list', '--porcelain', cwd=root).splitlines():
        if line.startswith('worktree '):
            path = line[9:]
        elif line.startswith('branch refs/heads/'):
            found[line[18:]] = path
    return found


def cached(key, make):
    """make() kept for LIVE_TTL seconds under key, for all tabs."""
    now = time.time()
    hit = _live_cache.get(key)
    if hit and now - hit[0] < LIVE_TTL:
        return hit[1]
    out = make()
    _live_cache[key] = (now, out)
    return out


def live(tree, feature):
    """The git part of a running task. It is kept for LIVE_TTL seconds per worktree and base branch, for all tabs."""
    def make():
        bs = load(os.path.join(tree, '.bf', 'sessions', 'build-state.json')) or {}
        dirty = [x for x in git('status', '--porcelain', cwd=tree).splitlines() if '.bf/' not in x]
        ahead = git('rev-list', '--count', '%s..HEAD' % feature, cwd=tree).strip()
        return {'phase': bs.get('phase'), 'phase_at': bs.get('updated_at'), 'changed': len(dirty),
                'commits': int(ahead) if ahead.isdigit() else 0}
    return cached(('live', tree, feature), make)


def _epoch(ts):
    try:
        return datetime.fromisoformat(ts.replace('Z', '+00:00')).timestamp()
    except (AttributeError, ValueError):
        return 0.0


def _iso(epoch):
    return datetime.fromtimestamp(epoch, timezone.utc).isoformat()


def _solo_state(run, tree, steps, at, goal, tasks, last, mode, ask=''):
    """An answer shaped like a team run. Step at is current, and a non-empty ask shows that it waits for the user."""
    marks = ['done' if i < at else 'planned' if i > at else 'waiting' if ask else 'now' for i in range(len(steps))]
    base = cached(('base', tree), lambda: default_base(tree))
    log = cached(('log', tree), lambda: git('log', '-n', '%d' % LOG_MAX, '--format=%cI\t%s', base + '..HEAD', cwd=tree)) if base else ''
    out_log = [{'ts': ts, 'cmd': 'commit', 'id': None, 'text': subject} for ts, _, subject in
               (x.partition('\t') for x in log.splitlines())]
    for t in tasks:
        if t['status'] == 'in_progress':
            t['live'] = live(tree, base)
    return {'run': run, 'current': '', 'goal': goal.replace('`', ''), 'branch': '', 'tasks': tasks, 'dod': [],
            'steps': [{'name': n, 'note': '', 'status': m} for n, m in zip(steps, marks)], 'guessed': False,
            'question': ask, 'finished': False, 'log': out_log[::-1], 'solo': True, 'mode': mode,
            'last': last, 'now': datetime.now(timezone.utc).isoformat()}


def _str_or_empty(v):
    """v when it is a string, else ''."""
    return v if isinstance(v, str) else ''


def _solo_build(tree):
    """Work of quick, full or micro from build-state.json, or None. It is skipped for a team developer, review or done."""
    sess = os.path.join(tree, '.bf', 'sessions')
    bs = load(os.path.join(sess, 'build-state.json'))
    if not isinstance(bs, dict) or bs.get('team') or bs.get('phase') == 'done':
        return None
    mode, phase, slug = bs.get('mode'), bs.get('phase'), bs.get('slug')
    if mode not in SOLO_CHAIN or not isinstance(phase, str) or not isinstance(slug, str) or re.search(r'[\0/\\]', slug):
        return None
    stamp = _str_or_empty(bs.get('build_timestamp'))
    status = _str_or_empty(bs.get('phase_status'))
    ask = SOLO_WAIT.get(status, '')
    if phase == 'verify' and bs.get('audit_started_at'):
        phase = 'review-impl'
    elif phase == 'execute' and status == 'awaiting_approval' and mode != 'micro':
        phase = 'plan'  # the plan approval is saved as phase execute
    names = SOLO_CHAIN[mode]
    step = SOLO_PHASE.get('finalize' if phase == 'collect-todos' else phase)
    at = names.index(step) if step in names else -1
    md = text(os.path.join(sess, '%s-%s-session-log.md' % (stamp, slug))) if '\0' not in stamp else ''
    # The forms of a real log: 1. t, Step 1: t, Step 1 - t (also a long dash) and **1. t**, with or without text after it.
    items = re.findall(r'^- \[([ xX])\] (?:\*\*)?(?:(\d+(?:\.\d+)?)\. |Step (\d+(?:\.\d+)?)(?:: | [\u2013\u2014-] ))?([^\n]*)', section(md, 'Todo'), re.M)
    numbered = any(dot or word for _, dot, word, _ in items)
    plans = dict(re.findall(r'^#{3,4} (?:Step|Prompt) (\d+(?:\.\d+)?)[^\n]*\n(.*?)(?=^#{3,4} |\Z)', section(md, 'Plan'), re.S | re.M))
    tasks, started, prev = [], False, None
    for i, (mark, dot, word, title) in enumerate(items, 1):
        n = dot or word or ('n%d' % i if numbered else str(i))  # an id that no numbered item has
        title = re.sub(r'(`[^`]*`)|\*\*', lambda m: m[1] or '', title).replace('`', '')  # bold goes, a ** in code stays
        status = 'done' if mark != ' ' else 'todo'
        if status == 'todo' and not started and step == 'Build' and not ask:
            status, started = 'in_progress', True
        tasks.append({'id': n, 'title': title, 'mode': 'step', 'model': None, 'status': status,
                      'rework': 0, 'deps': [prev] if prev else [], 'why': '', 'plan': plans.get(n, '').strip(),
                      'report': '', 'covers': [], 'history': []})
        prev = n
    return _solo_state('solo: ' + slug, tree, names, at, _str_or_empty(bs.get('idea')), tasks, _str_or_empty(bs.get('updated_at')), mode, ask)


def _solo_fix(tree):
    """The newest bug-fix log that has no Summary and changed within SOLO_HOURS, or None. The filled blocks are the chain."""
    sess = os.path.join(tree, '.bf', 'sessions')
    found = []
    for f in os.listdir(sess) if os.path.isdir(sess) else []:
        try:
            if f.endswith('-bug-fix-session-log.md'):
                found.append((os.path.getmtime(os.path.join(sess, f)), f))
        except OSError:
            continue
    if not found or time.time() - max(found)[0] > SOLO_HOURS * 3600:
        return None
    mtime, f = max(found)
    md = text(os.path.join(sess, f))
    if re.search(r'^## Summary', md, re.M):
        return None
    filled = [bool(section(md, b)) for _, b in BUG_BLOCKS]
    at = max([min(i + 1, 4) for i, x in enumerate(filled[:5]) if x] + [6 if filled[5] else 0])
    goal = next((x for x in section(md, 'Symptoms').splitlines() if x.strip()), '')
    return _solo_state('solo: bug-fix ' + f.split('-bug-fix')[0], tree, [n for n, _ in BUG_BLOCKS] + ['Summary'], at, goal, [],
                       _iso(mtime), 'bug-fix')


def solo_runs(root):
    """Unfinished work with no team, newest first: one entry per build state and per bug-fix log, in every checkout.
    The checkout of a team developer is left out. A fault in one checkout gives no entry for it."""
    def find():
        linked = [path for branch, path in worktrees(root).items() if not TEAM_BRANCH.match(branch)]
        return list(dict.fromkeys(map(os.path.realpath, [root] + linked)))
    out, names = [], set()
    for tree in cached(('trees', root), find):
        for read in (_solo_build, _solo_fix):
            try:
                s = read(tree)
            except Exception:  # a file that is not what the playbooks write must not stop the page
                continue
            if s:
                if s['run'] in names:
                    s['run'] += ' (%s)' % os.path.basename(tree)
                names.add(s['run'])
                out.append(s)
    return sorted(out, key=lambda s: _epoch(s['last']), reverse=True)


def plan_entries(plan):
    out = {}
    for m in re.finditer(r'^#{2,3} ([\w.-]+): ([^\n]*)\n(.*?)(?=^#{1,3} |\Z)', plan, re.S | re.M):
        body = m.group(3).strip()
        covers = re.search(r'\bcovers (DoD-[^\n]*)', body)
        why = re.search(r'^- why: ([^\n]*)', body, re.M)
        out[m.group(1)] = {'title': m.group(2), 'body': body, 'covers': _numbers(covers.group(1)) if covers else [],
                           'why': why.group(1) if why else ''}
    return out


def _ids_in(tail, ids):
    """Task ids named in tail, in order. 'a to b' takes every task between a and b on the board."""
    found = []
    tail = re.sub(r'\.(?=\s|$)', '', tail)
    for word in re.findall(r'[\w.-]+', tail):
        if word in ids and word not in found:
            found.append(word)
    for a, b in re.findall(r'([\w.-]+) to ([\w.-]+)', tail):
        if a in ids and b in ids:
            lo, hi = sorted((ids.index(a), ids.index(b)))
            found += [i for i in ids[lo:hi + 1] if i not in found]
    return [i for i in ids if i in found]


def coverage(plan, tasks):
    """DoD number -> {tasks, lead}, read from the Coverage section of the plan."""
    m = re.search(r'^#{2,3} [^\n]*coverage[^\n]*\n(.*?)(?=^#{1,3} |\Z)', plan, re.S | re.M | re.I)
    ids, out = [t['id'] for t in tasks], {}
    for head, tail in re.findall(r'(DoD-\d[^:\n]*):((?:(?!DoD-\d)[^\n])*)', m.group(1) if m else ''):
        found = _ids_in(tail, ids)
        for n in _numbers(head):
            cur = out.setdefault(n, {'tasks': [], 'lead': False})
            cur['tasks'] += [i for i in found if i not in cur['tasks']]
            cur['lead'] = cur['lead'] or (not found and bool(re.search(r'\blead\b|\bPhase\b', tail)))
    return out


def _numbers(head):
    """'DoD-1, 2, DoD-4 to DoD-6' gives 1, 2, 4, 5 and 6. A note in parentheses adds no number."""
    out = []
    for a, b in re.findall(r'(?:DoD-|,\s*|\band\s+)(\d+)(?:\s+to\s+(?:DoD-)?(\d+))?', re.sub(r'\([^)]*\)', '', head)):
        out += range(int(a), int(b or a) + 1)
    return out


def dod_items(brief, plan, entries, tasks):
    by_id = {t['id']: t for t in tasks}
    cov = coverage(plan, tasks)
    out = []
    for n, body in re.findall(r'^- DoD-(\d+)([^\n]*)', section(brief, 'Definition of Done'), re.M):
        n = int(n)
        ids = list(cov.get(n, {}).get('tasks', []))
        for t in tasks:
            if n in entries.get(t['id'], {}).get('covers', []) and t['id'] not in ids:
                ids.append(t['id'])
        cover = [by_id[i] for i in ids if i in by_id]
        if cover:
            fin = all(t['status'] in FINISHED for t in cover)
            st = 'built' if fin and any(t['status'] == 'done' for t in cover) else 'open'
        else:
            st = 'lead' if cov.get(n, {}).get('lead') else 'unlinked'
        out.append({'n': n, 'text': body.lstrip(': ').strip().replace('`', ''), 'status': st,
                    'tasks': [t['id'] for t in cover if st == 'built' or t['status'] not in FINISHED]})
    return out


def _chain(board):
    return POC if board.get('kind') == 'poc' else KNOWN


def derived_steps(board, brief, plan, tasks, d):
    """The lead's steps, guessed from the run files. Used for runs with no recorded step."""
    has_dod = bool(section(brief, 'Definition of Done'))
    open_tasks = [t for t in tasks if t['status'] not in FINISHED]
    passes = re.findall(r'Complexity pass: \S+ (started|done)', brief)
    pr = re.search(r'PR #?(\d+)', brief)
    built = bool(tasks) and not open_tasks
    kept = len([t for t in tasks if t['status'] != 'dropped'])
    flags = [
        ('Interview', has_dod, True, ''),
        ('Goal and done list', has_dod, bool(section(brief, 'Brainstorm')), ''),
        ('Plan', bool(tasks), has_dod, ''),
        ('Build', built, bool(tasks), '%d of %d tasks' % (kept - len(open_tasks), kept) if tasks else ''),
        ('Smoke run', False, False, ''),
        ('Complexity review', 'done' in passes, 'started' in passes, ''),
        ('Pull request', bool(pr), False, 'PR %s' % pr.group(1) if pr else ''),
        ('PR review', bool(re.search(r'/bf:review` on PR', brief)), False, ''),
        ('Retrospective', os.path.exists(os.path.join(d, 'retro.md')), False, ''),
        ('Report', run_mode(brief) == 'finished', False, ''),
    ]
    no_pr = board.get('has_github') is False
    return [{'name': n, 'status': 'done' if done else 'now' if now else 'planned', 'note': note}
            for n, done, now, note in flags if n in _chain(board) and not (n in PR_STEPS and no_pr and not done)]


def open_question(log):
    """(question, session that asked it) after the whole log. A fresh or resumed init clears it."""
    question, session = '', ''
    for e in log:
        ch = e.get('changes') or {}
        if e['cmd'] == 'init':
            question, session = '', ''
        elif e['cmd'] == 'step' and ch.get('question') is not None:
            question, session = ch['question'], ch.get('session') or ''
    return question, session


def _complexity_done(brief):
    started = set(re.findall(r'Complexity pass: (\S+) started', brief))
    done = set(re.findall(r'Complexity pass: (\S+) done', brief))
    return bool(done) and started <= done


def lead_steps(board, brief, plan, tasks, log, run_dir):
    """(steps, question, guessed). The chain comes from the log, the board and the brief on each call."""
    mode = run_mode(brief)
    over = mode != 'team'
    question = '' if over else open_question(log)[0]
    order = list(_chain(board))
    cur, ended, entered, extra = 'Interview', False, [], []
    for e in log:
        ch = e.get('changes') or {}
        if e['cmd'] == 'add' and ch.get('mode') in CODE_MODES and cur in EARLY:
            cur, ended = 'Plan', True
        elif e['cmd'] == 'step' and ch.get('step'):
            if ch['step'] not in order:
                order.insert(order.index('Build' if ended else cur) + 1, ch['step'])
                extra.append(ch['step'])
            cur, ended = ch['step'], False
            entered.append(cur)
    if not entered and section(brief, 'Definition of Done'):
        steps = derived_steps(board, brief, plan, tasks, run_dir)
        return [s for s in steps if not over or s['status'] == 'done'], question, True
    if mode == 'finished':
        cur = 'Report'
    ended = ended or over or (cur == 'Complexity review' and _complexity_done(brief))
    code = [t for t in tasks if t.get('mode') in CODE_MODES and t.get('status') != 'dropped']
    done_n = len([t for t in code if t['status'] == 'done'])
    no_pr = board.get('has_github') is False
    pos, first = order.index(cur), min(map(order.index, entered), default=0 if over else len(order))

    def left_out(name, status):
        """The lead jumped over it, the run is over, there is no GitHub, or Report has no finished code to report."""
        return (first < order.index(name) < pos and name not in entered) or (over and status == 'planned') \
            or (name in PR_STEPS and no_pr and name not in entered) \
            or (name == 'Report' and over and not (code and done_n == len(code)))

    steps = []
    for i, name in enumerate(order):
        note = ''
        extra_done = name in extra and name != cur  # an extra step that the lead left stays done
        status = 'done' if extra_done else 'planned' if i > pos else 'done' if i < pos or ended else 'waiting' if question else 'now'
        if name == 'Build' and code:
            note = '%d of %d tasks' % (done_n, len(code))
            if done_n < len(code):
                status, note = ('planned', 'stopped, ' + note) if over else ('now', note)
            elif ended:
                status = 'done'
        elif left_out(name, status):
            continue
        steps.append({'name': name, 'status': status, 'note': note})
    return steps, question, False


def _task_item(t, entries, log, trees, feature, poc):
    e = entries.get(t['id'], {})
    item = {k: t.get(k) for k in ('id', 'title', 'mode', 'model', 'status', 'deps', 'rework', 'repo', 'branch')}
    item.update(why=e.get('why', ''), plan=e.get('body', ''), covers=e.get('covers', []), history=[])
    for ev in log:
        if ev.get('id') != t['id']:
            continue
        ch = (ev.get('changes') or {}).get('status')
        if ev['cmd'] == 'add':
            item['history'].append({'ts': ev['ts'], 'to': 'todo'})
        elif isinstance(ch, list) and len(ch) == 2:
            item['history'].append({'ts': ev['ts'], 'to': ch[1]})
    if t.get('status') in ACTIVE and not poc and not t.get('repo'):
        tree = trees.get(t.get('branch') or '')
        if tree:
            item['live'] = live(tree, feature)
    return item


def state(team_dir, name, shown=''):
    """The full picture of one run. shown is the run that the page shows now. A name that is None or unknown gives
    the choice of default_run. It gives the empty answer when the solo work that was asked for or shown has ended
    and the choice is a team run that is not live."""
    with STATE_LOCK:
        return _state(team_dir, name, shown)


def _last(d):
    log = events(d)
    return _epoch(log[-1]['ts']) if log else 0.0


def default_run(team_dir, names, solos, shown='', name=''):
    """What the page opens with when no run is asked for: (kind, value).
    ('solo', entry), ('team', run name), ('unreadable', ''), ('ended', ''), ('none', '').
    The current run, or else the first of runs(), is compared with the newest solo entry. The newer one wins, but
    solo work replaces a live team run only when it is newer than its last event by more than SOLO_MARGIN seconds.
    Between solo entries the one that the page shows now (shown) stays until another one is newer by more than SOLO_MARGIN.
    'ended' means that the solo work asked for (name) or shown is over, and only a team run that is not live is left."""
    cur = text(os.path.join(team_dir, 'current')).strip()
    stuck = cur not in names and bool(cur) and os.path.isdir(os.path.join(team_dir, cur))
    team = cur if cur in names else names[0] if names and not stuck else None
    d = os.path.join(team_dir, team or cur)
    live_team = bool(team) and team == cur and run_mode(text(os.path.join(d, 'brief.md'))) == 'team'
    solo = next(iter(solos.values()), None)
    if solo:
        if not (team or stuck) or _epoch(solo['last']) - _last(d) > (SOLO_MARGIN if live_team else 0):
            held = solos.get(shown)
            return 'solo', held if held and _epoch(solo['last']) - _epoch(held['last']) <= SOLO_MARGIN else solo
    if stuck:
        return 'unreadable', ''
    asked = name or shown
    if team and not live_team and asked.startswith('solo: ') and asked not in solos:
        return 'ended', ''
    return ('team', team) if team else ('none', '')


def _state(team_dir, name, shown=''):
    root = os.path.dirname(os.path.dirname(team_dir))
    solos = {s['run']: s for s in solo_runs(root)}
    known = [{'name': n, 'last': s['last'], 'open': True, 'finished': False} for n, s in solos.items()] + runs(team_dir)
    names = [r['name'] for r in known if r['name'] not in solos]
    unreadable = {'error': 'The board file is being written or is not readable.', 'runs': known}
    if name in solos:
        return dict(solos[name], runs=known)
    if name not in names:
        kind, value = default_run(team_dir, names, solos, shown, name)
        if kind == 'solo':
            return dict(value, runs=known)
        if kind == 'ended':
            return {'empty': True, 'error': 'The solo work has ended.', 'runs': known}
        if kind == 'unreadable':
            return unreadable  # the current run has a folder but no readable board
        if kind == 'none':
            return {'empty': True, 'error': 'There is no team run or solo work in this project.', 'runs': known}
        name = value
    d = os.path.join(team_dir, name)
    board = load(os.path.join(d, 'board.json'))
    if not isinstance(board, dict):
        return unreadable
    brief, plan = text(os.path.join(d, 'brief.md')), text(os.path.join(d, 'plan.md'))
    entries, log = plan_entries(plan), events(d)
    poc = board.get('kind') == 'poc'
    feature = board.get('feature_branch', '')
    raw = [dict(t, status=t.get('status') or 'todo') for t in board.get('tasks', []) if isinstance(t, dict) and t.get('id')]
    trees = worktrees(root) if not poc and any(t.get('status') in ACTIVE for t in raw) else {}
    tasks = []
    for t in raw:
        item = _task_item(t, entries, log, trees, feature, poc)
        item['report'] = text(os.path.join(d, 'reports', t['id'] + '.md'))[:6000]
        tasks.append(item)
    steps, question, guessed = lead_steps(board, brief, plan, raw, log, d)
    goal = re.search(r'^Goal: ([^\n]*)', brief, re.M)
    if goal:
        goal = goal.group(1)
    else:
        lines = [x for x in section(brief, 'Goal').splitlines() if x.strip()]
        goal = lines[0] if lines else ''
    out_log = []
    for e in log:
        ch = e.get('changes') or {}
        if e['cmd'] == 'step':
            q = ch.get('question')
            out_log.append({'ts': e['ts'], 'cmd': 'step', 'id': None, 'step': ch.get('step') or '',
                            'ask': q or '', 'answered': q == ''})
        elif e['cmd'] in ('init', 'add', 'merge', 'recover') or isinstance(ch.get('status'), list):
            out_log.append({'ts': e['ts'], 'cmd': e['cmd'], 'id': e.get('id'),
                            'status': ch.get('status') if e['cmd'] != 'add' else None})
    return {'run': name, 'current': text(os.path.join(team_dir, 'current')).strip(),
            'goal': goal.replace('`', ''), 'branch': feature, 'tasks': tasks,
            'dod': dod_items(brief, plan, entries, raw), 'steps': steps, 'guessed': guessed,
            'question': question, 'finished': run_mode(brief) == 'finished', 'runs': known,
            'log': out_log[-60:], 'now': datetime.now(timezone.utc).isoformat()}


class Server(ThreadingHTTPServer):
    allow_reuse_address = False
    daemon_threads = True


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        # Only this machine may read it, also through a browser that another site tricks.
        port = self.server.server_address[1]
        if self.headers.get('Host') not in ('127.0.0.1:%d' % port, 'localhost:%d' % port):
            return self.reply(403, 'text/plain', b'forbidden')
        url = urlparse(self.path)
        if url.path == '/':
            return self.reply(200, 'text/html; charset=utf-8', self.server.page.encode())
        if url.path == '/state':
            self.server.last_seen, self.server.polled = time.time(), True
            query = parse_qs(url.query)
            want, shown = query.get('run', [''])[0], query.get('shown', [''])[0]
            return self.reply(200, 'application/json', json.dumps(state(self.server.team_dir, want, shown)).encode())
        if url.path == '/health':
            body = {'app': 'bf-team-dashboard', 'team_dir': os.path.realpath(self.server.team_dir),
                    'scripts': os.path.realpath(HERE), 'seen': int(time.time() - self.server.last_seen) if self.server.polled else None}
            return self.reply(200, 'application/json', json.dumps(body).encode())
        self.reply(404, 'text/plain', b'not found')

    def reply(self, code, kind, body):
        self.send_response(code)
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Security-Policy', CSP)
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


def make_server(team_dir, port):
    server = Server(('127.0.0.1', port), Handler)
    server.team_dir = team_dir
    server.page = text(PAGE)
    server.last_seen = server.idle_from = time.time()
    server.polled = False
    return server


def disabled(env):
    """(True, reason) when no server and no browser may start."""
    if env.get('BF_TEAM_DASHBOARD') == 'off':
        return True, 'turned off by BF_TEAM_DASHBOARD=off'
    if env.get('CLAUDE_CODE_ENTRYPOINT', '').startswith('sdk'):
        return True, 'headless session'
    return False, ''


def limits(env):
    """(idle seconds, seconds a finished or solo run keeps its page). BF_TEAM_DASHBOARD_IDLE replaces both."""
    try:
        v = float(env['BF_TEAM_DASHBOARD_IDLE'])
        return v, v
    except (KeyError, ValueError):
        return IDLE_LIMIT, OVER_LIMIT


def browser_command(env, platform, which=shutil.which):
    """(command name, '') or ('', reason). Opening a tab needs a desktop, and none on SSH or in CI."""
    for name in ('SSH_CONNECTION', 'SSH_TTY', 'CI'):
        if env.get(name):
            return '', 'no browser: %s is set' % name
    if platform == 'darwin':
        cmd = 'open'
    elif env.get('DISPLAY') or env.get('WAYLAND_DISPLAY'):
        cmd = 'xdg-open'
    else:
        return '', 'no browser: no display'
    if not which(cmd):
        return '', 'no browser: %s is missing' % cmd
    return cmd, ''


def probe(port, seconds=1, limit=16384):
    """The /health answer of whatever listens on port, or None. It takes at most `seconds` and reads `limit` bytes."""
    end = time.time() + seconds
    try:
        with socket.create_connection(('127.0.0.1', port), seconds) as c:
            c.sendall(b'GET /health HTTP/1.0\r\nHost: 127.0.0.1:%d\r\n\r\n' % port)
            data = b''
            while len(data) < limit and end > time.time():
                c.settimeout(end - time.time())
                chunk = c.recv(4096)
                if not chunk:
                    break
                data += chunk
        head, _, body = data.partition(b'\r\n\r\n')
        info = json.loads(body.decode())
        return info if b' 200 ' in head.split(b'\r\n')[0] and isinstance(info, dict) else None
    except (OSError, ValueError):
        return None


def _ours(health, team_dir):
    return bool(health) and health.get('app') == 'bf-team-dashboard' \
        and health.get('team_dir') == os.path.realpath(team_dir) \
        and health.get('scripts') == os.path.realpath(HERE)


def _recorded_port(team_dir):
    info = load(os.path.join(team_dir, 'dashboard.json'))
    port = info.get('port') if isinstance(info, dict) else None
    return port if isinstance(port, int) and not isinstance(port, bool) else 0


def start(team_dir, env, platform=sys.platform, create=False):
    """Start the server for team_dir, or find the one that runs. Returns {url, opened, reason}. It never raises.
    With create, the team folder is made first, after the check that nothing is turned off."""
    out = {'url': '', 'opened': False, 'reason': ''}
    try:
        off, reason = disabled(env)
        if off:
            out['reason'] = reason
            return out
        if create:
            os.makedirs(team_dir, exist_ok=True)
        if not os.path.isdir(team_dir):
            out['reason'] = 'no team folder'
            return out
        with open(os.path.join(team_dir, 'dashboard.lock'), 'a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            health, started = probe(_recorded_port(team_dir)), False
            if not _ours(health, team_dir):
                started = True
                subprocess.Popen([sys.executable, '-B', os.path.join(HERE, 'dashboard.py'), 'serve', team_dir],
                                 stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                 cwd='/', env=env, start_new_session=True)
                health, end = None, time.time() + 3
                while time.time() < end and not _ours(health, team_dir):
                    time.sleep(0.05)
                    port = _recorded_port(team_dir)
                    health = probe(port) if port else None
            if not _ours(health, team_dir):
                out['reason'] = 'the page server did not answer in 3 seconds'
                return out
        out['url'] = 'http://127.0.0.1:%d/' % _recorded_port(team_dir)
        cmd, why = browser_command(env, platform, lambda c: shutil.which(c, path=env.get('PATH')))
        if not cmd:
            out['reason'] = why
        elif started or health.get('seen') is None or health['seen'] > REOPEN_AFTER:
            subprocess.Popen([cmd, out['url']], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, env=env, start_new_session=True)
            out['opened'] = True
        else:
            out['reason'] = 'the page is already open'
    except Exception as e:  # start never breaks the caller
        out['reason'] = 'could not start the page server: %s' % e
    return out


def busy(team_dir):
    """True while a team run is open or solo work runs. A fault counts as no work, so one bad pass changes nothing."""
    try:
        cur = text(os.path.join(team_dir, 'current')).strip()
        return bool((cur and run_mode(text(os.path.join(team_dir, cur, 'brief.md'))) == 'team')
                    or solo_runs(os.path.dirname(os.path.dirname(team_dir))))
    except Exception:
        return False


def watch(server, env):
    """Stop the server when its record is gone or names another port, when nobody asks, or when all work is over."""
    idle, over = limits(env)
    interval = min(5.0, max(0.25, min(idle, over) / 2))
    own = server.server_address[1]
    over_since, before = None, time.time()
    while True:
        time.sleep(interval)
        now = time.time()
        slept = now - before > 3 * interval
        before = now
        if slept:  # the computer slept: both limits start again, so an open tab can poll first. last_seen stays the real last poll
            server.idle_from, over_since = now, over_since and now
        if _recorded_port(server.team_dir) != own or now - max(server.last_seen, server.idle_from) > idle:
            break
        over_since = None if busy(server.team_dir) else over_since or now
        if over_since and now - over_since > over:
            break
    server.shutdown()


def record_port(team_dir, port):
    tmp = os.path.join(team_dir, 'dashboard.json.%d.tmp' % os.getpid())
    with open(tmp, 'w') as f:
        json.dump({'port': port}, f)
    os.replace(tmp, os.path.join(team_dir, 'dashboard.json'))


def serve(team_dir, port):
    """Bind the asked port, else the recorded one, else any free one. Then write the record and serve."""
    server = None
    for want in ([port] if port else [_recorded_port(team_dir), 0]):
        try:
            server = make_server(team_dir, want)
            break
        except OSError:
            continue
    if server is None:
        sys.exit('no port')
    record_port(team_dir, server.server_address[1])
    print('http://127.0.0.1:%d/' % server.server_address[1], flush=True)
    threading.Thread(target=watch, args=(server, dict(os.environ)), daemon=True).start()
    server.serve_forever()


if __name__ == '__main__':
    if len(sys.argv) < 3 or sys.argv[1] != 'serve':
        sys.exit('usage: dashboard.py serve <team_dir> [port]')
    serve(os.path.abspath(sys.argv[2]), int(sys.argv[3]) if len(sys.argv) > 3 else 0)
