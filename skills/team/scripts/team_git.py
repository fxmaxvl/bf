"""Git helpers shared by the bf:team scripts (board.sh and landscape.sh)."""
import subprocess


def run(cmd, cwd):
    """Run cmd in cwd. Return (exit code, stdout), or (1, '') when cmd cannot run."""
    try:
        r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    except OSError:
        return 1, ''
    return r.returncode, r.stdout.strip()


def git(repo, *args):
    """Run git in repo. Return (exit code, stdout), or (1, '') when git cannot run."""
    return run(['git'] + list(args), repo)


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
