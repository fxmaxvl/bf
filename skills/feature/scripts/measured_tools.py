"""Run crapper, dryer and mutator and parse their output.

measured-gate.sh and refactor-scout's scout.py import this module. Each tool has one runner function that builds
the command, runs it, reads the exit code and returns parsed rows, and the notes go to a list the caller passes in.
The report text each caller builds from those rows stays with that caller.

The functions read and write paths relative to the current directory, which must be the repository root. The tools
write .metrics, target and coverage there, and has_report, parse_mutator_snapshots, mutator_backups_left and
run_dirs_cleaned look at the same place, so they give wrong results from any other directory.
"""
import contextlib
import glob
import json
import os
import re
import shutil
import signal
import subprocess

TOOLS = ["crapper", "dryer", "mutator"]
TERM_GRACE_S = 5
CRAP_LIMIT = 10
DRY_THRESHOLD = "0.82"  # the string is the exact dryer argument
USE_COVERAGE = "--use-existing-coverage"
NO_COVERAGE = "--no-coverage"
# The extensions the gate filters on. dryer reads none of the JavaScript ones, mutator reads exactly these, crapper
# also reads .bb, .mts and .cts, and dryer also reads .cljd, .bb, .mts and .cts. TOOL_EXTS has each tool's own set.
SUPPORTED = {".clj", ".cljs", ".cljc", ".java", ".go", ".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".rs", ".py"}
# From each tool's --help. dryer reads no JavaScript, crapper and mutator do.
TOOL_EXTS = {
    "crapper": {".clj", ".cljc", ".cljs", ".bb", ".java", ".go", ".ts", ".tsx", ".mts", ".cts", ".js", ".jsx",
                ".mjs", ".cjs", ".rs", ".py"},
    "dryer": {".clj", ".cljc", ".cljs", ".cljd", ".bb", ".java", ".go", ".ts", ".tsx", ".mts", ".cts", ".rs", ".py"},
    "mutator": {".clj", ".cljc", ".cljs", ".java", ".go", ".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".rs", ".py"},
}
WORKERS_DIR = "target/mutation-workers"
# Listed children first: mutator's worker trees hold symlinks into the project, so they go even when target stays.
RUN_DIRS = (".metrics", WORKERS_DIR, "target", "coverage")
# Every mutator worker runs the whole test suite, and a runner such as jest starts a process per core in each one,
# so one worker per core runs out of memory. A low cap trades wall time for memory.
MUTATOR_WORKERS = "2"
HELP_LIMIT_S = 30
# mutator prints a site-count warning before the line that says why it skipped, so the notes look past it.
MUTATOR_WARNING = ("WARNING:",)


def first_line(text, skip=()):
    """The first non-empty line that does not start with one of skip, else the first non-empty line."""
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    for line in lines:
        if not line.startswith(skip):
            return line[:200]
    return lines[0][:200] if lines else "no output"


def signal_group(proc, sig):
    try:
        os.killpg(proc.pid, sig)
    except OSError:
        pass


def run_tool(cmd, limit):
    """Run cmd for at most limit seconds. Returns (returncode, stdout, stderr), or None on timeout.
    A tool past its limit gets SIGTERM, so it can remove its own temporary trees, then SIGKILL after TERM_GRACE_S."""
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True,
                            stdin=subprocess.DEVNULL, start_new_session=True)
    try:
        stdout, stderr = proc.communicate(timeout=limit)
    except subprocess.TimeoutExpired:
        signal_group(proc, signal.SIGTERM)
        try:
            proc.communicate(timeout=TERM_GRACE_S)
        except subprocess.TimeoutExpired:
            pass
        signal_group(proc, signal.SIGKILL)
        proc.communicate()
        return None
    return proc.returncode, stdout, stderr


def check_tools(setup_sh, tools=TOOLS):
    """Return (ready, error): ready maps each installed tool to its path, error is setup.sh's error or None."""
    try:
        checked = subprocess.run(["bash", setup_sh, "check"] + list(tools), stdout=subprocess.PIPE,
                                 stderr=subprocess.PIPE, universal_newlines=True, stdin=subprocess.DEVNULL)
        data = json.loads(checked.stdout)
    except (OSError, ValueError):
        data = {}
    if "error" in data:
        return {}, data.get("error")
    ready = {}
    for tool in tools:
        entry = data.get(tool) or {}
        if entry.get("ready"):
            ready[tool] = entry["path"]
    return ready, None


def find_line(path, name):
    """crapper prints no line number, so this is the first line that declares the name."""
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            lines = handle.read().splitlines()
    except OSError:
        return 1
    word = re.escape(name)
    declared = re.compile(r"\b(?:def|fn|func|function|defn-?|fun)\s+(?:\([^)]*\)\s*)?" + word + r"\b")
    called = re.compile(r"\b" + word + r"\s*[(=:]")
    for pattern in (declared, called):
        for number, line in enumerate(lines, 1):
            if pattern.search(line):
                return number
    return 1


CLOJURE_EXTS = (".clj", ".cljs", ".cljc", ".cljd", ".bb")
JS_EXTS = (".ts", ".tsx", ".mts", ".cts", ".js", ".jsx", ".mjs", ".cjs")
# The build file crapper looks for from a source file up to the root, to find the module whose tests make coverage.
COVERAGE_MARKERS = {".java": ("pom.xml",), ".go": ("go.mod",), ".rs": ("Cargo.toml",),
                    ".py": ("pyproject.toml", "setup.cfg", "setup.py", "pytest.ini", "tox.ini")}
COVERAGE_MARKERS.update({e: ("package.json",) for e in JS_EXTS})


def nearest_dir(file_, markers):
    """The nearest folder, from the file's own up to the repository root (the current directory), that holds one of
    the marker files, tried in order, or None. crapper and mutator look for modules the same way."""
    root = os.path.realpath(".")
    for marker in markers:
        folder = os.path.dirname(os.path.realpath(file_))
        while True:
            if os.path.isfile(os.path.join(folder, marker)):
                return folder
            parent = os.path.dirname(folder)
            if folder == root or parent == folder:
                break
            folder = parent
    return None


def lcov_report(module, language):
    """crapper's report path for one module: target/coverage/<language>[/<module slug>]/lcov.info at the root."""
    rel = os.path.relpath(module, os.path.realpath("."))
    parts = ["target", "coverage", language] + ([] if rel == "." else [rel.replace(os.sep, "__")])
    return os.path.join(*(parts + ["lcov.info"]))


def coverage_module(path):
    """The module crapper runs the tests of to make coverage for path, or None when it has no way to: Java with no
    pom.xml, Go with no go.mod, Rust with no Cargo.toml, JavaScript with no package.json, Clojure with no deps.edn or
    bb.edn at the root. Python with no project file uses the root."""
    ext = os.path.splitext(path)[1]
    if ext in CLOJURE_EXTS:
        return os.path.realpath(".") if os.path.isfile("deps.edn") or os.path.isfile("bb.edn") else None
    module = nearest_dir(path, COVERAGE_MARKERS.get(ext, ()))
    return module or (os.path.realpath(".") if ext == ".py" else None)


def has_report(path):
    """True when the coverage report crapper reads for path is on disk."""
    ext = os.path.splitext(path)[1]
    if ext in CLOJURE_EXTS:
        return os.path.isdir("target/coverage")
    module = coverage_module(path)
    if module is None:
        return False
    if ext == ".java":
        return os.path.isfile(os.path.join(module, "target", "site", "jacoco", "jacoco.xml"))
    if ext == ".go":
        return os.path.isfile(os.path.join(module, "target", "coverage", "go", "coverage.out"))
    if ext == ".rs":
        return os.path.isfile(lcov_report(module, "rust"))
    if ext == ".py":
        return os.path.isfile(lcov_report(module, "python"))
    return os.path.isfile("coverage/lcov.info") or os.path.isfile(lcov_report(module, "typescript"))


def shown_list(items, limit=3):
    """At most limit items in backticks, then 'and N more'."""
    shown = ", ".join("`%s`" % item for item in items[:limit])
    return shown + (" and %d more" % (len(items) - limit) if len(items) > limit else "")


def coverage_flag(has):
    return USE_COVERAGE if has else NO_COVERAGE


def parse_crapper(text):
    rows = []
    after_rule = False
    for line in text.splitlines():
        if line.startswith("---"):
            after_rule = True
            continue
        parts = line.split()
        if not after_rule or len(parts) < 5:
            continue
        name, cc, cov, crap = parts[0], parts[-3], parts[-2], parts[-1]
        if not cc.isdigit():
            continue
        rows.append((name, int(cc), None if cov == "N/A" else float(cov.rstrip("%")),
                     None if crap == "N/A" else float(crap)))
    return rows


def parse_dryer(text):
    found = []
    score = None
    spans = []
    for line in text.splitlines():
        match = re.match(r"^DUPLICATE score=([0-9.]+)$", line)
        if match:
            score, spans = match.group(1), []
            continue
        match = re.match(r"^  (.+):(\d+)-(\d+)$", line)
        if match and score is not None:
            spans.append((match.group(1), match.group(2), match.group(3)))
            if len(spans) == 2:
                found.append((score, spans[0], spans[1]))
                score = None
    return found


def edn_string(value):
    return value.replace('\\"', '"').replace("\\\\", "\\")


def survivor_row(form, source):
    """One (file, line, survived, function) tuple for a snapshot form with survivors, else None."""
    body = form.group(2)
    survived = re.search(r":survived (\d+)", body)
    if not survived or int(survived.group(1)) == 0:
        return None
    line = re.search(r":line (\d+)", body)
    file_ = re.search(r':file "((?:[^"\\]|\\.)*)"', body)
    name = edn_string(form.group(1)).split("/", 1)[-1]
    return (edn_string(file_.group(1)) if file_ else source, int(line.group(1)) if line else 1,
            int(survived.group(1)), name)


def snapshot_survivors(text, wanted):
    source = re.search(r':source "((?:[^"\\]|\\.)*)"', text)
    source = edn_string(source.group(1)) if source else None
    if source not in wanted:
        return []
    forms = re.finditer(r'\{:id "((?:[^"\\]|\\.)*)"([^{}]*)\}', text)
    return [row for row in (survivor_row(form, source) for form in forms) if row]


def parse_mutator_snapshots(paths):
    """Read the forms of .metrics/mutate/*.edn. The stdout table has no file or line."""
    wanted = set(paths)
    found = []
    for snapshot in sorted(glob.glob(os.path.join(".metrics", "mutate", "*.edn"))):
        try:
            with open(snapshot, encoding="utf-8") as handle:
                text = handle.read()
        except OSError:
            continue
        found += snapshot_survivors(text, wanted)
    return found


def mutator_backups_left():
    return any(files for _, _, files in os.walk("target/mutator-backup"))


def crapper_rows(file_, mode, text):
    """The functions of one crapper report at or over CRAP_LIMIT. Without coverage the score is the complexity."""
    rows = []
    for name, cc, cov, crap in parse_crapper(text):
        score = crap if (mode == USE_COVERAGE and crap is not None) else None
        value = score if score is not None else cc
        if value >= CRAP_LIMIT:
            rows.append({"file": file_, "function": name, "cc": cc, "coverage": cov, "crap": score,
                         "score": value, "mode": mode})
    return rows


def run_crapper(path, files, mode_for, limit_for, notes, scored=None):
    """Run crapper once per file. mode_for(file) gives the coverage flag and limit_for() the seconds left for the
    next call. Returns the rows at or over CRAP_LIMIT and adds the time-limit and failure notes. Each file crapper
    scored goes into scored when the caller passes a list."""
    rows = []
    failure = None
    for file_ in files:
        limit = limit_for()
        mode = mode_for(file_)
        result = run_tool([path, mode, file_], limit) if limit > 1 else None
        if result is None:
            notes.append("crapper hit its time limit, later files were not scored.")
            break
        code, stdout, stderr = result
        if code != 0:
            failure = failure or "crapper failed on %s: %s" % (file_, first_line(stderr or stdout))
            continue
        rows += crapper_rows(file_, mode, stdout)
        if scored is not None:
            scored.append(file_)
    if failure:
        notes.append(failure)
    return rows


def dryer_rows(text):
    """One row per pair: score, score_text (the score as dryer printed it) and the spans a and b."""
    rows = []
    for score, left, right in parse_dryer(text):
        sides = [{"file": f, "start": int(a), "end": int(b)} for f, a, b in (left, right)]
        rows.append({"score": float(score), "score_text": score, "a": sides[0], "b": sides[1]})
    return rows


def run_dryer(path, files, limit_for, notes):
    """Run dryer over all files at DRY_THRESHOLD. limit_for() gives the seconds left. Returns the pair rows,
    empty after a note."""
    limit = limit_for()
    result = run_tool([path, "--threshold", DRY_THRESHOLD] + files, limit) if limit > 1 else None
    if result is None:
        notes.append("dryer hit its time limit, no duplicates reported.")
        return []
    if result[0] != 0:
        notes.append("dryer failed: %s" % first_line(result[2] or result[1]))
        return []
    return dryer_rows(result[1])


def mutator_testable(files):
    """(kept, dropped): mutator tests Java only with mvn from the nearest pom.xml, so in a Bazel or Gradle project
    its baseline fails with no reason given. Those Java files are dropped."""
    dropped = [f for f in files if os.path.splitext(f)[1] == ".java" and nearest_dir(f, ("pom.xml",)) is None]
    return [f for f in files if f not in dropped], dropped


def mutator_mode(files):
    return coverage_flag(all(has_report(f) for f in files))


def mutator_rows(snapshots):
    """One row per function with survivors, from the (file, line, survived, function) snapshot tuples."""
    return [{"file": f, "line": line, "survived": n, "function": name, "score": n} for f, line, n, name in snapshots]


def worker_flags(path, limit, notes):
    """--max-workers when this mutator has it. setup clones mutator's latest commit, and an older clone rejects
    an option it does not know."""
    result = run_tool([path, "--help"], limit)
    if result is None or result[0] != 0:
        notes.append("mutator --help failed or timed out, so mutator runs with one worker per core.")
        return []
    if "--max-workers" not in result[1] + result[2]:
        notes.append("this mutator has no --max-workers, so it runs with one worker per core. "
                     "Run /bf:setup to update it.")
        return []
    return ["--max-workers", MUTATOR_WORKERS]


def run_mutator(path, files, mode, limit_for, notes):
    """Run mutator on files in one coverage mode. limit_for() gives the seconds left. Exit code 2 means it skipped
    the run, 0 and 3 mean a result. Returns one row per function with survivors, or None after a note, so a caller
    can tell a skipped run from a clean one."""
    budget_note = "mutator hit the time budget, no mutation result reported."
    limit = limit_for()
    if limit <= 1:
        notes.append(budget_note)
        return None
    flags = worker_flags(path, min(HELP_LIMIT_S, limit - 1), notes)
    limit = limit_for()
    result = run_tool([path] + flags + [mode] + files, limit) if limit > 1 else None
    if result is None:
        notes.append(budget_note)
        return None
    if result[0] == 2:
        notes.append("mutator skipped: %s" % first_line(result[2] or result[1], MUTATOR_WARNING))
        return None
    if result[0] not in (0, 3):
        notes.append("mutator failed: %s" % first_line(result[2] or result[1], MUTATOR_WARNING))
        return None
    return mutator_rows(parse_mutator_snapshots(files))


def mutate(path, files, limit_for, notes):
    """Drop the files mutator cannot test, with a note, pick the coverage mode from the rest and run mutator once.
    Returns (rows, mode, kept). rows is None when mutator did not run or gave no result, and kept is empty when it
    did not start."""
    kept, dropped = mutator_testable(files)
    if dropped:
        notes.append("mutator left out %s: no pom.xml from the file up to the repository root, and mutator tests "
                     "Java only with mvn." % shown_list(dropped))
    if not kept:
        return None, None, []
    mode = mutator_mode(kept)
    return run_mutator(path, kept, mode, limit_for, notes), mode, kept


def existing_run_dirs():
    return {name: os.path.exists(name) for name in RUN_DIRS}


def remove_created_dirs(existed):
    """Remove the RUN_DIRS the run created. target stays while mutator backup copies of source files are in it."""
    keep_target = mutator_backups_left()
    for name in RUN_DIRS:
        if existed[name] or not os.path.isdir(name) or (name == "target" and keep_target):
            continue
        shutil.rmtree(name, ignore_errors=True)


def clear_stale_workers(notes):
    """Remove a target/mutation-workers left by a mutator run that died: jest loads its copies as tests and fails
    the baseline. A live run of a second gate or scout in the same checkout loses its workers too, which is the
    cost of the fix. The tree is left alone when it or target is a symlink, so the removal never leaves the project."""
    if not os.path.isdir(WORKERS_DIR):
        return
    root = os.path.realpath(".")
    if os.path.islink("target") or os.path.islink(WORKERS_DIR) or \
            not os.path.realpath(WORKERS_DIR).startswith(root + os.sep):
        notes.append("left %s from an earlier run in place: it or target is a symlink." % WORKERS_DIR)
        return
    try:
        shutil.rmtree(WORKERS_DIR)
    except OSError:
        notes.append("could not remove all of %s from an earlier run, so mutator may fail its baseline." % WORKERS_DIR)


@contextlib.contextmanager
def run_dirs_cleaned(clear_workers=False, notes=None):
    """Record the RUN_DIRS on entry and remove the ones the block created on exit, also after an exception. With
    clear_workers, set when mutator will run, a worker tree from a run that died goes first, and a problem with it
    goes into notes, which the caller must then pass."""
    if clear_workers:
        clear_stale_workers(notes)
    existed = existing_run_dirs()
    try:
        yield
    finally:
        remove_created_dirs(existed)
