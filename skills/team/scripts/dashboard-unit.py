"""Unit cases for the pure functions of dashboard.py. dashboard-smoke.sh runs this file."""
import json
import os
import shutil
import socket
import sys
import tempfile
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import dashboard  # noqa: E402

failed = 0


def check(name, got, want):
    global failed
    if got == want:
        print("PASS unit: " + name)
    else:
        failed += 1
        print("FAIL unit: %s: got %r, want %r" % (name, got, want))


def init(resumed=False):
    return {"cmd": "init", "id": None, "changes": {"resumed": resumed, "kind": "feature"}}


def step(name="", ask=None, session=""):
    return {"cmd": "step", "id": None, "changes": {"step": name, "question": ask, "session": session}}


def add(tid, mode="micro"):
    return {"cmd": "add", "id": tid, "changes": {"id": tid, "mode": mode, "status": "todo"}}


def task(tid, status="todo", mode="micro"):
    return {"id": tid, "title": tid, "mode": mode, "status": status}


def chain(log, tasks=(), brief="", plan="", kind="feature", **extra):
    board = dict(extra, kind=kind, tasks=list(tasks))
    log = [dict(e, ts="2026-01-01T00:00:%02dZ" % i) for i, e in enumerate(log)]
    return dashboard.lead_steps(board, brief, plan, list(tasks), log, "/nonexistent")


def view(steps):
    return [(s["name"], s["status"]) for s in steps]


def by(steps, name):
    return [s for s in steps if s["name"] == name][0]


# Fresh run and role tasks.
steps, q, guessed = chain([init()])
check("fresh init: Interview now", by(steps, "Interview")["status"], "now")
check("fresh init: later steps planned", by(steps, "Build")["status"], "planned")
check("fresh init: not guessed", guessed, False)
steps, q, guessed = chain([init(), add("pm1", "product")], [task("pm1", mode="product")])
check("role task keeps Interview now", by(steps, "Interview")["status"], "now")
check("role task leaves Build planned", by(steps, "Build")["status"], "planned")

# A code task after the Plan step ends Plan and starts Build.
steps, q, guessed = chain([init(), step("Plan"), add("t1")], [task("t1")])
check("Plan done after a code task", by(steps, "Plan")["status"], "done")
check("Interview done before the first recorded step", by(steps, "Interview")["status"], "done")
check("Build now with a count", (by(steps, "Build")["status"], by(steps, "Build")["note"]), ("now", "0 of 1 tasks"))
check("no other step is now", [s["name"] for s in steps if s["status"] == "now"], ["Build"])
steps, q, guessed = chain([init(), add("t1")], [task("t1")])
check("a code task with no step ends Interview", (by(steps, "Interview")["status"], by(steps, "Build")["status"]), ("done", "now"))

# Review adds tasks while the lead is in PR review.
steps, q, guessed = chain([init(), step("PR review"), add("t1"), add("t2")], [task("t1", "done"), task("t2")])
check("PR review stays now", by(steps, "PR review")["status"], "now")
check("Build now beside it", (by(steps, "Build")["status"], by(steps, "Build")["note"]), ("now", "1 of 2 tasks"))

# Stepping back.
steps, q, guessed = chain([init(), step("Complexity review"), step("Pull request"), step("Complexity review")],
                          [task("t1", "done")])
check("step back plans later steps", (by(steps, "Complexity review")["status"], by(steps, "Pull request")["status"]), ("now", "planned"))

# Skipped steps.
steps, q, guessed = chain([init(), step("Complexity review"), step("Retrospective")], [task("t1", "done")])
names = [s["name"] for s in steps]
check("skipped PR steps are left out", ("Pull request" in names, "PR review" in names), (False, False))
check("Retrospective now", by(steps, "Retrospective")["status"], "now")

# Extra step.
steps, q, guessed = chain([init(), step("PR review"), step("Paid evals")], [task("t1", "done")])
names = [s["name"] for s in steps]
check("extra step follows the step before it", names[names.index("PR review") + 1], "Paid evals")
check("extra step is now", by(steps, "Paid evals")["status"], "now")

# One rule for every step: planned after the current one, done before it, left out when it was skipped.
cx_done = "- Complexity pass: r done\n"
for label, brief in (("while it runs", ""), ("after it ends", cx_done)):
    steps, q, guessed = chain([init(), step("Goal and done list"), step("Complexity review")], [task("t1", "done")], brief=brief)
    check("a skipped step stays out " + label, "Plan" in [s["name"] for s in steps], False)
steps, q, guessed = chain([init(), step("Paid evals")], [task("t1", "done")])
check("an extra step recorded first leaves Report planned", (by(steps, "Report")["status"], by(steps, "Paid evals")["status"]), ("planned", "now"))
steps, q, guessed = chain([init(), step("Build", "Which one?")], [task("t1", "done")])
check("a question on Build with every task done waits", by(steps, "Build")["status"], "waiting")
steps, q, guessed = chain([init(), step("Plan"), add("t1"), step("Checkpoint review")], [task("t1", "done")])
names = [s["name"] for s in steps]
check("a step recorded after the tasks stands after Build", names[names.index("Build") + 1], "Checkpoint review")
check("and Build is done", by(steps, "Build")["status"], "done")

steps, q, guessed = chain([init(), step("Plan"), add("t1"), step("Checkpoint review"), step("Build")], [task("t1", "done")])
check("an extra step that the lead left stays done", (by(steps, "Checkpoint review")["status"], by(steps, "Build")["status"]), ("done", "now"))
steps, q, guessed = chain([init(), step("Plan"), add("t1"), step("Checkpoint review"), step("Build"), step("Checkpoint review")], [task("t1", "done")])
check("entering an extra step again makes it now", (by(steps, "Checkpoint review")["status"], by(steps, "Build")["status"]), ("now", "done"))

# Questions.
log = [init(), step("Plan", "Approve?")]
steps, q, guessed = chain(log)
check("question open", q, "Approve?")
check("step with a question waits", by(steps, "Plan")["status"], "waiting")
steps, q, guessed = chain(log + [step("Build")])
check("a step keeps the question", q, "Approve?")
steps, q, guessed = chain(log + [step("", "")])
check("an empty ask clears it", q, "")
steps, q, guessed = chain(log + [step("", "Second?")])
check("a new ask replaces it", q, "Second?")
steps, q, guessed = chain(log + [init(True)])
check("a resume clears the question", q, "")
check("a resume keeps the step", by(steps, "Plan")["status"], "now")

# Solo and back to a team.
solo = "## Decisions\n- Size check: solo\n"
steps, q, guessed = chain([init(), step("Plan", "Ok?")], brief=solo)
check("solo shows no step now or planned", [s["status"] for s in steps if s["status"] in ("now", "planned", "waiting")], [])
check("solo shows no question", q, "")
team = solo + "- Size check: team\n"
steps, q, guessed = chain([init(), step("Plan"), step("Build"), step("Plan")], [task("t1", "done")], brief=team)
check("back to a team: Plan now", by(steps, "Plan")["status"], "now")
steps, q, guessed = chain([init(), step("Plan"), add("t1")], [task("t1")], brief=team)
check("back to a team: a task after the step ends Plan", by(steps, "Plan")["status"], "done")

check("a size line that starts with team is not solo", dashboard.run_mode("- Size check: team. Too big for solo.\n"), "team")
check("a size line that starts with solo is solo", dashboard.run_mode("- Size check: solo, one file\n"), "solo")
check("a size line that starts with /bf: is solo", dashboard.run_mode("- Size check: /bf:quick\n"), "solo")

# Finished and stopped.
fin = "## Decisions\n- Run: finished\n"
steps, q, guessed = chain([init(), step("Plan"), add("t1"), step("Report", "Old?")], [task("t1", "done")], brief=fin)
check("finished: nothing now or planned", [s["status"] for s in steps if s["status"] != "done"], [])
check("finished: Report done", by(steps, "Report")["status"], "done")
check("finished: no question", q, "")
steps, q, guessed = chain([init(), step("Plan"), add("t1"), add("t2")], [task("t1", "done"), task("t2")], brief=fin)
check("stopped run: Build note", by(steps, "Build")["note"], "stopped, 1 of 2 tasks")
check("stopped run: no Report", "Report" in [s["name"] for s in steps], False)

steps, q, guessed = chain([init(), step("Interview")], brief=fin)
check("finished with no code task: no Report", "Report" in [s["name"] for s in steps], False)
steps, q, guessed = chain([init(), step("Interview")], brief=solo + "- Run: finished\n")
check("finished solo run with no task: no Report", "Report" in [s["name"] for s in steps], False)

# Complexity review ends by its done line.
cx = "## Decisions\n- Complexity pass: r done\n"
steps, q, guessed = chain([init(), step("Complexity review")], [task("t1", "done")], brief=cx)
check("complexity done: no step now", [s["name"] for s in steps if s["status"] == "now"], [])
check("complexity done: Complexity review done", by(steps, "Complexity review")["status"], "done")
check("complexity done: Pull request planned", by(steps, "Pull request")["status"], "planned")
steps, q, guessed = chain([init(), step("Complexity review")], [task("t1", "done")],
                          brief="- Complexity pass: r done\n- Complexity pass: s started\n")
check("complexity open while a repo is started", by(steps, "Complexity review")["status"], "now")

# No GitHub and poc.
steps, q, guessed = chain([init(), step("Plan")], has_github=False)
check("no GitHub: no PR steps", [n for n in [s["name"] for s in steps] if n in ("Pull request", "PR review")], [])
steps, q, guessed = chain([init(), step("Plan")], brief="- There is no PR comment left open\n", has_github=True)
check("a brief line about a PR does not hide the PR steps", by(steps, "PR review")["status"], "planned")
steps, q, guessed = chain([init(), step("Pull request")], has_github=False)
check("no GitHub: a recorded PR step still shows", by(steps, "Pull request")["status"], "now")
steps, q, guessed = chain([init(), step("Smoke run")], kind="poc")
check("poc steps", [s["name"] for s in steps],
      ["Interview", "Goal and done list", "Plan", "Build", "Smoke run", "Retrospective", "Report"])

pt = lambda status="done": task("p1", status, "poc")
steps, q, guessed = chain([init(), step("Plan"), add("p1", "poc")], [pt("in_progress")], kind="poc")
check("poc task running: Plan done, Build now", (by(steps, "Plan")["status"], by(steps, "Build")["status"], by(steps, "Build")["note"]), ("done", "now", "0 of 1 tasks"))
steps, q, guessed = chain([init(), step("Plan"), add("p1", "poc"), step("Smoke run")], [pt()], kind="poc")
check("poc smoke run: Build done, Smoke run now", [dict(view(steps)).get(n) for n in ("Build", "Smoke run")], ["done", "now"])
poc_log = [init(), step("Plan"), add("p1", "poc")]
steps, q, guessed = chain(poc_log, [pt()], brief=fin, kind="poc")
check("poc finished: Build and Report done", [dict(view(steps)).get(n) for n in ("Build", "Report")], ["done", "done"])
steps, q, guessed = chain(poc_log, [pt("in_progress")], brief=fin, kind="poc")
check("poc finished with an open task: stopped, no Report", ([s["note"] for s in steps if s["name"] == "Build"], "Report" in [s["name"] for s in steps]), (["stopped, 0 of 1 tasks"], False))

# Guess for older runs.
dod = "## Definition of Done\n- DoD-1: it works\n"
steps, q, guessed = chain([init(), add("t1")], [task("t1")], brief=dod)
check("older run with a DoD, no step event: guessed", guessed, True)

steps, q, guessed = chain([init(), add("t1")], [task("t1")], brief=dod, has_github=False)
check("guessed chain with no GitHub: no PR steps", [s["name"] for s in steps if s["name"] in ("Pull request", "PR review")], [])
steps, q, guessed = chain([init(), add("t1")], [task("t1")], brief=dod, has_github=True)
check("guessed chain with GitHub: PR steps", [s["name"] for s in steps if s["name"] in ("Pull request", "PR review")], ["Pull request", "PR review"])
steps, q, guessed = chain([init(), add("p1", "poc")], [task("p1", mode="poc")], brief=dod, kind="poc")
check("guessed poc chain: the poc steps only", [s["name"] for s in steps], dashboard.POC)

# Coverage and DoD.
t1, t2, t3 = task("t1", "done"), task("t2", "done"), task("t3")
plan = "## Coverage\nDoD-1: t1. DoD-2: lead, Phase 5.\n"
cov = dashboard.coverage(plan, [t1, t2, t3])
check("coverage: linked", cov.get(1), {"tasks": ["t1"], "lead": False})
check("coverage: lead", cov.get(2), {"tasks": [], "lead": True})
check("coverage: absent", cov.get(3), None)
cov = dashboard.coverage("## Coverage\n- DoD-13 to DoD-16: Phase 5. DoD-17: t2.\n- DoD-1, DoD-2: t1 to t3\n", [t1, t2, t3])
check("coverage: DoD range", sorted(n for n in cov if n >= 13), [13, 14, 15, 16, 17])
check("coverage: range of ids", cov[2]["tasks"], ["t1", "t2", "t3"])
check("coverage: several items", cov[1]["tasks"], ["t1", "t2", "t3"])
cov = dashboard.coverage("### Plan coverage\n1. DoD-4: t2\n", [t1, t2, t3])
check("coverage: a heading with coverage in it", cov.get(4), {"tasks": ["t2"], "lead": False})

cov = dashboard.coverage("## Coverage\n- DoD-5 (changed at R1): t3\n- DoD-1, 2, DoD-4 to DoD-6: t1\n", [t1, t2, t3])
check("coverage: a note before the colon adds no number", cov[5]["tasks"], ["t3", "t1"])
check("coverage: a list and a range", sorted(cov), [1, 2, 4, 5, 6])
check("coverage: the note number is not linked", cov[1]["tasks"], ["t1"])

brief = "## Definition of Done\n- DoD-1: built\n- DoD-2: by lead\n- DoD-3: nobody\n- DoD-4: dropped\n- DoD-5: open\n"
plan = "## Coverage\nDoD-1: t1. DoD-2: lead. DoD-4: t4. DoD-5: t3.\n"
items = dashboard.dod_items(brief, plan, {}, [t1, t3, task("t4", "dropped")])
check("DoD statuses", [d["status"] for d in items], ["built", "lead", "unlinked", "open", "open"])

# The plan accepts two heading levels.
entries = dashboard.plan_entries("## t1: First\n- why: a\ncovers DoD-1\n### t2: Second\nbody\n")
check("plan entries: both levels", sorted(entries), ["t1", "t2"])
check("plan entries: covers", entries["t1"]["covers"], [1])

entries = dashboard.plan_entries("## t1: A\n- covers DoD-1, 2, 4, 9 (free tests), 10\n## t2: B\n- covers DoD-6, DoD-7, DoD-15\n"
                                 "## t3: C\n- a unit case covers 3 inputs\n")
check("plan entries: covers with a note", entries["t1"]["covers"], [1, 2, 4, 9, 10])
check("plan entries: covers with DoD- on each", entries["t2"]["covers"], [6, 7, 15])
check("plan entries: covers in normal text is no link", entries["t3"]["covers"], [])

# Torn last line and damaged folders.
tmp = tempfile.mkdtemp()
try:
    team_dir = os.path.join(tmp, ".bf", "team")
    for name, board in (("good", "{\"tasks\": []}"), ("bad", "{not json"), ("null", "{\"tasks\": null}")):
        os.makedirs(os.path.join(team_dir, name))
        with open(os.path.join(team_dir, name, "board.json"), "w") as f:
            f.write(board)
    with open(os.path.join(team_dir, "good", "events.jsonl"), "w") as f:
        f.write(json.dumps({"ts": "2026-01-01T00:00:00Z", "cmd": "init", "changes": {}}) + "\n")
        f.write(json.dumps({"ts": 5, "cmd": "init", "changes": {}}) + "\n")
        f.write(json.dumps({"ts": "2026-01-01T00:00:01Z", "cmd": "step", "changes": "x"}) + "\n{\"ts\": \"2026-01-0")
    with open(os.path.join(team_dir, "current"), "w") as f:
        f.write("good\n")
    check("torn last line and damaged lines: the good event counts", len(dashboard.events(os.path.join(team_dir, "good"))), 1)
    check("runs skips a damaged folder", [r["name"] for r in dashboard.runs(team_dir)], ["good"])
    check("state still works with a damaged folder and event lines", dashboard.state(team_dir, None)["run"], "good")
    with open(os.path.join(team_dir, "good", "board.json"), "w") as f:
        f.write('{"tasks": [{"id": "x", "mode": "micro"}]}')
    check("a task with no status counts as todo", dashboard.state(team_dir, None)["tasks"][0]["status"], "todo")
    with open(os.path.join(team_dir, "current"), "w") as f:
        f.write("bad\n")
    check("the current run is damaged: error, not another run", "error" in dashboard.state(team_dir, None), True)
    check("the current run is damaged and asked for: error", "error" in dashboard.state(team_dir, "bad"), True)
    check("the current run is damaged, another run asked for: that run", dashboard.state(team_dir, "good")["run"], "good")
    with open(os.path.join(team_dir, "current"), "w") as f:
        f.write("gone\n")
    check("current names no folder: another run", dashboard.state(team_dir, None)["run"], "good")
finally:
    shutil.rmtree(tmp, ignore_errors=True)

# A computer sleep is not idle time and not time after the run ended.
class Stop(Exception):
    pass


class Clock:
    def __init__(self, jumps):
        self.now, self.jumps = 1000.0, jumps

    def time(self):
        return self.now

    def sleep(self, seconds):
        if not self.jumps:
            raise Stop()
        self.now += self.jumps.pop(0) or seconds


class Server:
    def __init__(self, team_dir):
        self.team_dir, self.server_address, self.stopped = team_dir, (None, 7), False
        self.last_seen = self.started = 1000.0

    def shutdown(self):
        self.stopped = True


def watched(brief, jumps):
    tmp = tempfile.mkdtemp()
    try:
        os.makedirs(os.path.join(tmp, "r"))
        for name, body in (("dashboard.json", '{"port": 7}'), ("current", "r"), ("r/brief.md", brief)):
            with open(os.path.join(tmp, name), "w") as f:
                f.write(body)
        server, real = Server(tmp), dashboard.time
        dashboard.time = Clock(jumps)
        try:
            dashboard.watch(server, {"BF_TEAM_DASHBOARD_IDLE": "10"})
        except Stop:
            pass
        finally:
            dashboard.time = real
        return server
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


check("a long sleep is not idle time", watched("", [0, 3600, 0]).stopped, False)
check("a sleep does not change the time of the last poll", watched("", [0, 3600, 0]).last_seen, 1000.0)
check("a page that never asks still stops the server", watched("", [0, 0, 0, 0]).stopped, True)
check("a long sleep is not time after the run ended", watched("- Run: finished\n", [0, 3600, 0]).stopped, False)
check("a finished run still stops the server", watched("- Run: finished\n", [0, 0, 0, 0]).stopped, True)

# A server that answers slowly cannot hold probe for long.
def slow_server():
    listener = socket.socket()
    listener.bind(("127.0.0.1", 0))
    listener.listen(1)

    def serve():
        conn, _ = listener.accept()
        try:
            conn.recv(1024)
            conn.sendall(b"HTTP/1.0 200 OK\r\n\r\n")
            for _ in range(8):
                time.sleep(0.5)
                conn.sendall(b" ")
        except OSError:
            pass
        conn.close()
        listener.close()
    threading.Thread(target=serve, daemon=True).start()
    return listener.getsockname()[1]


began = time.time()
got = dashboard.probe(slow_server())
check("probe gives up on a slow answer within about a second", (got, time.time() - began < 2), (None, True))

# start() opens a tab when no page asked for state, or none did for REOPEN_AFTER seconds.
def start_with(seen):
    tmp = tempfile.mkdtemp()
    opened, real = [], (dashboard.probe, dashboard.browser_command, dashboard.subprocess.Popen)
    try:
        with open(os.path.join(tmp, "dashboard.json"), "w") as f:
            f.write('{"port": 7}')
        health = {"app": "bf-team-dashboard", "team_dir": os.path.realpath(tmp),
                  "scripts": os.path.realpath(dashboard.HERE), "seen": seen}
        dashboard.probe = lambda port: health
        dashboard.browser_command = lambda env, platform, which=None: ("open", "")
        dashboard.subprocess.Popen = lambda cmd, **kw: opened.append(cmd)
        return dashboard.start(tmp, {})["opened"], opened
    finally:
        dashboard.probe, dashboard.browser_command, dashboard.subprocess.Popen = real
        shutil.rmtree(tmp, ignore_errors=True)


check("a page that polled a moment ago gets no second tab", start_with(5)[0], False)
check("a page that has not polled for a while gets a second tab", start_with(dashboard.REOPEN_AFTER + 1)[0], True)
check("a server that no page asked yet gets a tab", start_with(None)[0], True)

# A fault inside start() is reported, never raised.
tmp = tempfile.mkdtemp()
real_probe, dashboard.probe = dashboard.probe, lambda port: 1 / 0
try:
    out = dashboard.start(tmp, {})
    check("a fault inside start is reported", (out["url"], out["reason"].startswith("could not start")), ("", True))
finally:
    dashboard.probe = real_probe
    shutil.rmtree(tmp, ignore_errors=True)

# Browser rules.
def found(path):
    return "/usr/bin/" + path


def none_found(path):
    return None


check("macOS uses open", dashboard.browser_command({}, "darwin", found), ("open", ""))
check("Linux with DISPLAY uses xdg-open", dashboard.browser_command({"DISPLAY": ":0"}, "linux", found), ("xdg-open", ""))
check("Linux with WAYLAND_DISPLAY uses xdg-open", dashboard.browser_command({"WAYLAND_DISPLAY": "w"}, "linux", found), ("xdg-open", ""))
check("Linux with no display opens nothing", dashboard.browser_command({}, "linux", found)[0], "")
check("SSH_CONNECTION opens nothing", dashboard.browser_command({"SSH_CONNECTION": "a b c d"}, "darwin", found)[0], "")
check("SSH_TTY opens nothing", dashboard.browser_command({"SSH_TTY": "/dev/pts/1"}, "darwin", found)[0], "")
check("CI opens nothing", dashboard.browser_command({"CI": "true"}, "darwin", found)[0], "")
check("a missing command opens nothing", dashboard.browser_command({}, "darwin", none_found)[0], "")
check("every refusal gives a reason", bool(dashboard.browser_command({"CI": "1"}, "darwin", found)[1]), True)
check("off switch", dashboard.disabled({"BF_TEAM_DASHBOARD": "off"})[0], True)
check("headless session", dashboard.disabled({"CLAUDE_CODE_ENTRYPOINT": "sdk-cli"})[0], True)
check("interactive session", dashboard.disabled({"CLAUDE_CODE_ENTRYPOINT": "cli"}), (False, ""))
check("idle limits from the env", dashboard.limits({"BF_TEAM_DASHBOARD_IDLE": "7"}), (7.0, 7.0))
check("default idle limits", dashboard.limits({}), (14400.0, 1800.0))
check("a bad idle value falls back", dashboard.limits({"BF_TEAM_DASHBOARD_IDLE": "x"}), (14400.0, 1800.0))

print("---- unit: %d failed" % failed)
sys.exit(1 if failed else 0)
