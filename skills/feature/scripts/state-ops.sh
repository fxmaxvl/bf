#!/usr/bin/env bash
# state-ops.sh — Read, update, or initialize build-state.json.
#
# Usage:
#   bash state-ops.sh                          # read: output state + computed artifact paths as JSON
#   bash state-ops.sh key=value [key2=value2]  # update: set fields, auto-bumps updated_at
#   bash state-ops.sh --init --slug <slug> --idea <idea> \
#                     [--mode quick|full] \
#                     [--jira-key PROJ-123 --jira-url <url>] \
#                     [--gh-issue 42]          # init: create build-state.json, output paths JSON
#   bash state-ops.sh --archive                # move build-state.json and its run's files to .bf/sessions/archive/, print the new state path (nothing when no state exists)
#
# --init also writes paths.untracked_baseline: the untracked files outside .bf/ at session start,
# NUL-delimited. finalize-git.sh --baseline reads it to tell files the session created from strays.
#
# Update supports dot notation for nested fields:
#   phase=execute
#   phase_status=in_progress
#   artifacts.plan=20260409T14-dark-mode-session-log.md
#   collect_todos=true
#   commit_only=true
#   jira.enabled=true
#
# Boolean values (true/false) and null are written as JSON primitives, not strings.

set -euo pipefail

python3 - "$@" << 'EOF'
import json
import os
import subprocess
import sys
from datetime import datetime, timezone

def git_root():
    r = subprocess.run(['git', 'rev-parse', '--show-toplevel'], capture_output=True, text=True)
    if r.returncode != 0:
        print("Error: not inside a git repository", file=sys.stderr)
        sys.exit(1)
    return r.stdout.strip()

PARALLEL_AUDIT_DEFAULT = True
AUTO_FIX_STYLE_DEFAULT = False
SKIP_PLAN_GATES_DEFAULT = False
CONFIG_DEFAULTS = {'parallel_audit': PARALLEL_AUDIT_DEFAULT, 'auto_fix_style': AUTO_FIX_STYLE_DEFAULT,
                   'skip_plan_gates': SKIP_PLAN_GATES_DEFAULT}

def bool_or(value, default):
    return value if isinstance(value, bool) else default

def read_config():
    """Read ~/.bf/config.json and return resolved feature flags.

    Returns a dict with {'parallel_audit': bool, 'auto_fix_style': bool, 'skip_plan_gates': bool}.
    Each flag takes its default when the file is missing, malformed, or the key is absent;
    an explicit `"parallel_audit": false` opts out of the concurrent audit stack.
    """
    config_path = os.path.expanduser('~/.bf/config.json')
    try:
        with open(config_path) as f:
            data = json.load(f)
        if not isinstance(data, dict):
            data = {}
        return {k: bool_or(data.get(k), d) for k, d in CONFIG_DEFAULTS.items()}
    except FileNotFoundError:
        return dict(CONFIG_DEFAULTS)
    except (json.JSONDecodeError, OSError) as e:
        print(f"Warning: could not read {config_path}: {e}", file=sys.stderr)
        return dict(CONFIG_DEFAULTS)

REQUIRED_KEYS = ('slug', 'build_timestamp', 'mode', 'phase', 'phase_status')  # read_output indexes these

def load_state():
    """Return build-state.json as a dict, or None when it is not a JSON object with REQUIRED_KEYS."""
    try:
        with open(state_path) as f:
            state = json.load(f)
    except (json.JSONDecodeError, UnicodeDecodeError):
        return None
    return state if isinstance(state, dict) and all(k in state for k in REQUIRED_KEYS) else None

def set_nested(obj, dotted_key, value):
    keys = dotted_key.split('.')
    for key in keys[:-1]:
        if key not in obj or not isinstance(obj[key], dict):
            obj[key] = {}
        obj = obj[key]
    obj[keys[-1]] = value

def parse_value(raw):
    if raw == 'true':  return True
    if raw == 'false': return False
    if raw == 'null':  return None
    return raw

def artifact_paths(adir, prefix):
    session_log = os.path.join(adir, f'{prefix}-session-log.md')
    temp        = os.path.join(adir, f'{prefix}-temp.md')
    return {
        # physical files
        'session_log': session_log,
        'temp':        temp,
        'untracked_baseline': os.path.join(adir, f'{prefix}-untracked-at-start'),
        # persistent artifacts — all in session_log
        'spec':        session_log,
        'plan':        session_log,
        'todo':        session_log,
        'backlog':     session_log,
        'deployment':  session_log,
        # ephemeral artifacts — all in temp
        'qa':                temp,
        'design_report':     temp,
        'impl_report':       temp,
        'complexity_report': temp,
        'consistency_report': temp,
        # block headers (used to scope reads/appends within the merged files)
        'block_spec':               '## Spec',
        'block_plan':               '## Plan',
        'block_todo':               '## Todo',
        'block_backlog':            '## Backlog',
        'block_deployment':         '## Deployment',
        'block_qa':                 '## QA',
        'block_design_report':      '## Design Report',
        'block_impl_report':        '## Implementation Review',
        'block_complexity_report':  '## Complexity Report',
        'block_consistency_report': '## Consistency Report',
        'block_context':            '## Context',
        'block_decisions':          '## Decisions',
    }

def read_output(root, state):
    slug  = state['slug']
    ts    = state['build_timestamp']
    adir  = os.path.join(root, '.bf', 'sessions')
    prefix = f'{ts}-{slug}'
    print(json.dumps({
        'slug':            slug,
        'build_timestamp': ts,
        'idea':            state.get('idea'),
        'mode':            state['mode'],
        'phase':           state['phase'],
        'phase_status':    state['phase_status'],
        'updated_at':      state.get('updated_at'),
        'parallel_audit':  state.get('parallel_audit', PARALLEL_AUDIT_DEFAULT),
        'auto_fix_style':  state.get('auto_fix_style', AUTO_FIX_STYLE_DEFAULT),
        'skip_plan_gates': state.get('skip_plan_gates', SKIP_PLAN_GATES_DEFAULT),
        'team':            state.get('team') is True,
        'rework_base':     state.get('rework_base'),
        'collect_todos':   state.get('collect_todos'),
        'commit_only':     state.get('commit_only'),
        'audit_started_at': state.get('audit_started_at'),
        'pending_fixes':   state.get('pending_fixes'),
        'fix_base':        state.get('fix_base'),
        'fixing':          state.get('fixing'),
        'artifacts_dir':   adir,
        'artifact_prefix': prefix,
        'paths':           artifact_paths(adir, prefix),
        'github_issue':    state.get('github_issue', {}),
        'jira':            state.get('jira', {}),
    }, indent=2))

args = sys.argv[1:]

# ── Read-config mode (no git repo required) ────────────────────────────────
if args and args[0] == '--read-config':
    print(json.dumps(read_config()))
    sys.exit(0)

root = git_root()
state_path = os.path.join(root, '.bf', 'sessions', 'build-state.json')

# ── Archive mode ───────────────────────────────────────────────────────────
if args and args[0] == '--archive':
    # Another session can clean up the state between the probe and this call. The goal holds either way.
    if not os.path.exists(state_path):
        print(f"Note: no build-state.json at {state_path}, nothing to archive.", file=sys.stderr)
        sys.exit(0)
    state = load_state()
    sdir = os.path.dirname(state_path)
    adir = os.path.join(sdir, 'archive')
    os.makedirs(adir, exist_ok=True)
    named = bool(state and state.get('build_timestamp') and state.get('slug'))
    if named:
        prefix = f"{state['build_timestamp']}-{state['slug']}"
    else:
        prefix = 'corrupt' if state is None else 'unnamed'
    # The run's own files go with it, so a new run with the same prefix starts clean.
    suffixes = ['build-state.json', 'session-log.md', 'temp.md', 'untracked-at-start']
    moves = [(state_path, 'build-state.json')] + [
        (os.path.join(sdir, f'{prefix}-{s}'), s) for s in suffixes[1:] if named]
    n, tag = 1, prefix
    while any(os.path.exists(os.path.join(adir, f'{tag}-{s}')) for s in suffixes):
        n += 1
        tag = f'{prefix}-{n}'
    for src, s in moves:
        if os.path.exists(src):
            os.replace(src, os.path.join(adir, f'{tag}-{s}'))
    print(os.path.join(adir, f'{tag}-build-state.json'))
    sys.exit(0)

# ── Init mode ──────────────────────────────────────────────────────────────
if args and args[0] == '--init':
    params = {}
    i = 1
    while i < len(args):
        key = args[i]
        if key in ('--slug', '--idea', '--mode', '--jira-key', '--jira-url', '--gh-issue'):
            if i + 1 >= len(args):
                print(f"Error: {key} requires a value", file=sys.stderr)
                sys.exit(1)
            params[key.lstrip('-').replace('-', '_')] = args[i + 1]
            i += 2
        else:
            print(f"Error: unknown --init argument '{key}'", file=sys.stderr)
            sys.exit(1)

    for required in ('slug', 'idea'):
        if required not in params:
            print(f"Error: --{required} is required for --init", file=sys.stderr)
            sys.exit(1)

    if os.path.exists(state_path):
        print(f"Error: build-state.json already exists at {state_path}. Delete it or resume the existing run.", file=sys.stderr)
        sys.exit(1)

    slug     = params['slug']
    idea     = params['idea']
    mode     = params.get('mode', 'full')
    now      = datetime.now(timezone.utc)
    ts       = now.strftime('%Y%m%dT%H')
    iso_now  = now.isoformat()
    jira_key = params.get('jira_key')
    jira_url = params.get('jira_url')
    gh_issue = params.get('gh_issue')

    adir = os.path.join(root, '.bf', 'sessions')
    os.makedirs(adir, exist_ok=True)

    state = {
        'idea': idea,
        'slug': slug,
        'build_timestamp': ts,
        'mode': mode,
        'phase': 'refine' if mode == 'quick' else 'brainstorm',
        'phase_status': 'in_progress',
        'github_issue': {
            'enabled': gh_issue is not None,
            'number': int(gh_issue) if gh_issue else None,
        },
        'jira': {
            'enabled': jira_key is not None,
            'ticket_key': jira_key,
            'ticket_url': jira_url,
            'pending_questions': None,
        },
        'collect_todos': None,
        'commit_only': None,
        **read_config(),
        'artifacts': {'spec': None, 'plan': None, 'todo': None, 'backlog': None},
        'created_at': iso_now,
        'updated_at': iso_now,
    }

    with open(state_path, 'w') as f:
        json.dump(state, f, indent=2)

    prefix = f'{ts}-{slug}'
    untracked = subprocess.run(
        ['git', 'ls-files', '-z', '--others', '--exclude-standard', '--', '.', ':!.bf'],
        cwd=root, capture_output=True, check=True).stdout
    with open(artifact_paths(adir, prefix)['untracked_baseline'], 'wb') as f:
        f.write(untracked)
    print(json.dumps({
        'slug':            slug,
        'build_timestamp': ts,
        'mode':            mode,
        'phase':           state['phase'],
        'parallel_audit':  state['parallel_audit'],
        'auto_fix_style':  state['auto_fix_style'],
        'skip_plan_gates': state['skip_plan_gates'],
        'artifacts_dir':   adir,
        'artifact_prefix': prefix,
        'paths':           artifact_paths(adir, prefix),
        'github_issue':    state['github_issue'],
        'jira':            state['jira'],
    }, indent=2))

# ── Read / Update mode ─────────────────────────────────────────────────────
else:
    if not os.path.exists(state_path):
        print(json.dumps({'error': f'build-state.json not found at {state_path}'}), file=sys.stderr)
        sys.exit(1)

    state = load_state()
    if state is None:
        print(json.dumps({'error': f'build-state.json at {state_path} is not a valid build state', 'corrupt': True}), file=sys.stderr)
        sys.exit(1)

    if not args:
        # Read mode
        read_output(root, state)
    else:
        # Update mode
        for arg in args:
            if '=' not in arg:
                print(f"Error: invalid argument '{arg}' — expected key=value or --init", file=sys.stderr)
                sys.exit(1)
            key, _, raw = arg.partition('=')
            set_nested(state, key.strip(), parse_value(raw))

        state['updated_at'] = datetime.now(timezone.utc).isoformat()

        with open(state_path, 'w') as f:
            json.dump(state, f, indent=2)

        print(f"Updated: {', '.join(args)}")
EOF
