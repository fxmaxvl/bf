"""Git helpers shared by the bf:team scripts (board.sh and landscape.sh)."""
import subprocess


def _git(repo, *args):
    """Run git in repo. Return (exit code, stdout), or (1, '') when git cannot run."""
    try:
        r = subprocess.run(['git'] + list(args), cwd=repo, capture_output=True, text=True)
    except OSError:
        return 1, ''
    return r.returncode, r.stdout.strip()


def default_branch(repo):
    """The bare name of the default branch of repo, never raising.

    Order: origin/HEAD, then local main or master, then the current branch.
    The result is '' when none apply, such as a detached HEAD with no main or master.
    """
    code, head = _git(repo, 'symbolic-ref', '--short', 'refs/remotes/origin/HEAD')
    if code == 0 and head:
        return head[len('origin/'):] if head.startswith('origin/') else head
    for name in ('main', 'master'):
        if _git(repo, 'rev-parse', '--verify', '--quiet', 'refs/heads/' + name)[0] == 0:
            return name
    return _git(repo, 'branch', '--show-current')[1]
