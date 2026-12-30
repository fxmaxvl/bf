"""Git helpers shared by the bf:team scripts (board.sh, landscape.sh and dashboard.py)."""
import subprocess


def run(cmd, cwd, timeout=None):
    """Run cmd in cwd. Return (exit code, stdout), or (1, '') when cmd cannot run or takes longer than timeout seconds."""
    try:
        r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return 1, ''
    return r.returncode, r.stdout.strip()


def git(repo, *args, timeout=None):
    """Run git in repo. Return (exit code, stdout), or (1, '') when git cannot run or takes longer than timeout seconds."""
    return run(['git'] + list(args), repo, timeout)


def default_branch(repo):
    """The bare name of the default branch of repo, never raising.

    Order: origin/HEAD, then local main, then local master.
    The result is '' when none exist, which means the default branch is unknown.
    """
    code, head = git(repo, 'symbolic-ref', '--short', 'refs/remotes/origin/HEAD')
    if code == 0 and head:
        return head[len('origin/'):] if head.startswith('origin/') else head
    for name in ('main', 'master'):
        if git(repo, 'rev-parse', '--verify', '--quiet', 'refs/heads/' + name)[0] == 0:
            return name
    return ''


def default_base(repo):
    """The ref to count the commits of a branch from, never raising. The order is the one of changed-packages.sh --print-base.

    It gives a ref such as origin/main, because a count starts at the remote tip.
    default_branch gives a bare name, because its callers name that branch or cut a new one from it.
    The result is '' when none exist. Each git call stops after 5 seconds, because the live page waits for it.
    """
    code, ref = git(repo, 'symbolic-ref', 'refs/remotes/origin/HEAD', timeout=5)
    if code == 0 and ref:
        return ref[len('refs/remotes/'):]
    return next((b for b in ('origin/main', 'origin/master', 'main', 'master')
                 if git(repo, 'rev-parse', '--verify', '--quiet', b, timeout=5)[0] == 0), '')


def github_slug(repo):
    """The owner/repo of the origin URL of repo when it points at github.com, else ''. Never raises."""
    code, url = git(repo, 'remote', 'get-url', 'origin')
    if code != 0 or 'github.com' not in url:
        return ''
    slug = url.split('github.com', 1)[1].lstrip(':/')
    return slug[:-4] if slug.endswith('.git') else slug


def github_remote(repo):
    """True when the origin URL of repo points at github.com, never raising."""
    return bool(github_slug(repo))
