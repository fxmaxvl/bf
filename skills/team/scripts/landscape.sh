#!/usr/bin/env bash
# Survey the repos a bf:team run touches: git facts, rule files, ADRs and spec frameworks.
# Usage: landscape.sh < <file with one repo path per line>
# Output: one JSON object, {"repos":[...], "openspec_cli":bool, "specify_cli":bool}. Per repo:
#   path, git (bool), remote (owner/repo or ""), default_branch, current_branch, dirty,
#   rules (host-rules.sh), adr (resolve-adr.sh: adr_dir and count), bf_conventions (paths),
#   frameworks: openspec {dir, specs, active_changes[]} and spec_kit {dir, feature_specs[]} when found.
# A path that does not exist yields {"path":..., "error":"missing"}.
set -euo pipefail

PLUGIN_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
HOST_RULES="$PLUGIN_ROOT/skills/scan-conventions/scripts/host-rules.sh"
RESOLVE_ADR="$PLUGIN_ROOT/skills/adr-writer/scripts/resolve-adr.sh"
paths=$(cat)

TEAM_SCRIPTS="$(cd "$(dirname "$0")" && pwd)" HOST_RULES="$HOST_RULES" RESOLVE_ADR="$RESOLVE_ADR" PATHS="$paths" python3 -B - <<'PY'
import json, os, shutil, subprocess, sys

sys.path.insert(0, os.environ['TEAM_SCRIPTS'])
import team_git

def run(cmd, cwd):
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    return r.returncode, r.stdout.strip()

def as_json(text, default):
    try:
        return json.loads(text)
    except ValueError:
        return default

def git_facts(path):
    code, top = run(['git', 'rev-parse', '--show-toplevel'], path)
    if code != 0:
        return {'git': False}
    url = run(['git', 'remote', 'get-url', 'origin'], top)[1]
    remote = ''
    if 'github.com' in url:
        remote = url.split('github.com', 1)[1].lstrip(':/')
        remote = remote[:-4] if remote.endswith('.git') else remote
    return {'git': True, 'root': top, 'remote': remote,
            'default_branch': team_git.default_branch(top),
            'current_branch': run(['git', 'branch', '--show-current'], top)[1],
            'dirty': bool(run(['git', 'status', '--porcelain', '--untracked-files=no'], top)[1])}

def openspec(root):
    d = os.path.join(root, 'openspec')
    if not os.path.isdir(d):
        return None
    changes = os.path.join(d, 'changes')
    active = sorted(c for c in os.listdir(changes)
                    if c != 'archive' and os.path.isdir(os.path.join(changes, c))) if os.path.isdir(changes) else []
    specs = os.path.join(d, 'specs')
    return {'dir': d, 'specs': sorted(os.listdir(specs)) if os.path.isdir(specs) else [], 'active_changes': active}

def spec_kit(root):
    d = os.path.join(root, '.specify')
    if not os.path.isdir(d):
        return None
    specs = os.path.join(root, 'specs')
    found = sorted(s for s in os.listdir(specs)
                   if os.path.isfile(os.path.join(specs, s, 'spec.md'))) if os.path.isdir(specs) else []
    return {'dir': d, 'feature_specs': found}

repos = []
for raw in os.environ['PATHS'].splitlines():
    if not raw.strip():
        continue
    path = os.path.abspath(os.path.expanduser(raw.strip()))
    if not os.path.isdir(path):
        repos.append({'path': path, 'error': 'missing'})
        continue
    info = {'path': path}
    info.update(git_facts(path))
    root = info.get('root', path)
    info['rules'] = as_json(run(['bash', os.environ['HOST_RULES']], root)[1], []) if info['git'] else []
    adr = as_json(run(['bash', os.environ['RESOLVE_ADR']], root)[1], {}) if info['git'] else {}
    info['adr'] = {'dir': adr.get('adr_dir', '') if adr.get('dir_exists') else '', 'count': len(adr.get('adrs', []))}
    conv = os.path.join(root, '.bf', 'conventions')
    info['bf_conventions'] = sorted(os.path.join(conv, f) for f in os.listdir(conv)) if os.path.isdir(conv) else []
    frameworks = {}
    for name, probe in (('openspec', openspec), ('spec_kit', spec_kit)):
        found = probe(root)
        if found:
            frameworks[name] = found
    info['frameworks'] = frameworks
    repos.append(info)

print(json.dumps({'repos': repos, 'openspec_cli': bool(shutil.which('openspec')),
                  'specify_cli': bool(shutil.which('specify'))}))
PY
