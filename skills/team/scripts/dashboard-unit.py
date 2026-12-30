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
CX = "- Complexity pass: r done\n"
for label, brief in (("while it runs", ""), ("after it ends", CX)):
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
cx = "## Decisions\n" + CX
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

steps, q, guessed = chain([init(), add("t1"), add("t2")], [task("t1", "done"), task("t2", "dropped")], brief=dod)
check("guessed chain: a dropped task is not counted", by(steps, "Build")["note"], "1 of 1 tasks")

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
                                 "## t3: C\n- a unit case covers 3 inputs\n## t4: D\n- the hook, covers DoD-1, 2 and 4\n")
check("plan entries: covers with a note", entries["t1"]["covers"], [1, 2, 4, 9, 10])
check("plan entries: covers with DoD- on each", entries["t2"]["covers"], [6, 7, 15])
check("plan entries: covers in normal text is no link", entries["t3"]["covers"], [])
check("plan entries: covers inside a line, with and", entries["t4"]["covers"], [1, 2, 4])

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

# Solo work: a state file or a bug-fix log in a checkout of the repo.
def put(path, body):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(body if isinstance(body, str) else json.dumps(body))


def bstate(root, **kw):
    bs = {"slug": "s", "build_timestamp": "20260101T10", "mode": "quick", "phase": "plan", "phase_status": "in_progress",
          "idea": "the `idea`", "updated_at": "2026-01-01T10:00:00+00:00"}
    put(os.path.join(root, ".bf", "sessions", "build-state.json"), dict(bs, **kw))


def solos(root):
    dashboard._live_cache.clear()
    return dashboard.solo_runs(root)


def one(root, **kw):
    bstate(root, **kw)
    got = solos(root)
    return got[0] if got else None


def at(s):
    return [(x["name"], x["status"]) for x in s["steps"] if x["status"] != "planned" and x["status"] != "done"]


def git_in(root, *args):
    dashboard.git("-c", "user.name=t", "-c", "user.email=t@t", *args, cwd=root)


tmp = tempfile.mkdtemp()
try:
    s = one(tmp, phase="research")
    check("solo quick: chain", [x["name"] for x in s["steps"]], ["Scope", "Research", "Plan", "Build", "Tests", "Code review", "Push and PR"])
    check("solo quick: research is now, scope is done", (at(s), s["steps"][0]["status"]), ([("Research", "now")], "done"))
    check("solo: name, goal and flag", (s["run"], s["goal"], s["solo"], s["finished"], s["guessed"]), ("solo: s", "the idea", True, False, False))
    check("solo: no question while it runs", s["question"], "")
    s = one(tmp, mode="full", phase="review-design")
    check("solo full: chain with brainstorm and design review", [x["name"] for x in s["steps"]][:3], ["Brainstorm", "Design review", "Research"])
    check("solo full: design review is now", at(s), [("Design review", "now")])
    s = one(tmp, mode="micro", phase="clarify")
    check("solo micro: its own chain", ([x["name"] for x in s["steps"]], at(s)),
          (["Clarify", "Build", "Tests", "Code review", "Push and PR"], [("Clarify", "now")]))
    check("solo micro: review-impl is Code review", at(one(tmp, mode="micro", phase="review-impl")), [("Code review", "now")])
    check("solo: verify is Tests", at(one(tmp, phase="verify")), [("Tests", "now")])
    check("solo: verify with an audit start is Code review", at(one(tmp, phase="verify", audit_started_at=1)), [("Code review", "now")])
    check("solo: collect-todos is the last step", at(one(tmp, mode="full", phase="collect-todos")), [("Push and PR", "now")])
    s = one(tmp, phase="execute", phase_status="awaiting_approval")
    check("solo quick: the plan approval waits at Plan", (at(s), s["question"]), ([("Plan", "waiting")], "Your OK is needed in the chat."))
    check("solo micro: execute that waits is Build", at(one(tmp, mode="micro", phase="execute", phase_status="awaiting_approval")), [("Build", "waiting")])
    check("solo: the finalize gate waits at Push and PR", at(one(tmp, phase="finalize", phase_status="awaiting_approval")), [("Push and PR", "waiting")])
    check("solo: an unknown phase raises nothing and has no current step", at(one(tmp, phase="weird")), [])
    check("solo: a phase that is no text is skipped", one(tmp, phase=5), None)
    for label, kw in (("a list as mode", {"mode": ["quick"]}), ("a NUL in the slug", {"slug": "a\0b"}),
                      ("a path separator in the slug", {"slug": "../x"}), ("a backslash in the slug", {"slug": "a\\b"}),
                      ("a list as slug", {"slug": ["s"]})):
        check("solo: skipped, " + label, one(tmp, **kw), None)
    check("solo: a number as idea gives an empty goal", one(tmp, idea=5)["goal"], "")
    check("solo: a list as idea gives an empty goal", one(tmp, idea=["x"])["goal"], "")
    check("solo: a number as updated_at gives an empty time", one(tmp, updated_at=5)["last"], "")
    check("solo: a number as build_timestamp gives no tasks", one(tmp, build_timestamp=5, phase="execute")["tasks"], [])
    check("solo: a NUL in build_timestamp gives no tasks", one(tmp, build_timestamp="a\0b", phase="execute")["tasks"], [])
    s = one(tmp, phase_status="waiting_answer", phase="brainstorm", mode="full")
    check("solo: a wait for an answer shows as waiting", (at(s), s["question"]), ([("Brainstorm", "waiting")], "Your answer is needed in the chat."))
    check("solo: a list as phase_status is no wait", one(tmp, phase_status=["x"], phase="research")["question"], "")
    check("solo: the mode is in the answer", (one(tmp, mode="full")["mode"], one(tmp, mode="micro")["mode"]), ("full", "micro"))
    sess = os.path.join(tmp, ".bf", "sessions")
    os.chmod(sess, 0)
    try:
        if os.access(sess, os.R_OK):
            print("SKIP unit: unreadable sessions folder (the process can read it anyway)")
        else:
            check("solo: an unreadable sessions folder gives nothing and raises nothing", solos(tmp), [])
    finally:
        os.chmod(sess, 0o755)

    # Work that is not solo, and files that cannot be read.
    for label, kw in (("a team developer", {"team": True}), ("review mode", {"mode": "review"}), ("a finished build", {"phase": "done"}),
                      ("poc mode", {"mode": "poc"}), ("no slug", {"slug": None}), ("no phase", {"phase": None})):
        check("solo: skipped, " + label, one(tmp, **kw), None)
    for label, body in (("not JSON", "{oops"), ("not an object", "[1]"), ("empty", "")):
        put(os.path.join(tmp, ".bf", "sessions", "build-state.json"), body)
        check("solo: skipped, " + label, solos(tmp), [])
    check("solo: a missing folder gives nothing", solos(os.path.join(tmp, "none")), [])

    # Tasks come from the Todo list of the session log.
    log = os.path.join(tmp, ".bf", "sessions", "20260101T10-s-session-log.md")
    put(log, "## Plan\n### Approach\nx\n#### Step 1: One\nplan one\n#### Step 2: Two\nplan two\n\n## Todo\n"
             "- [x] 1. One `a`\n- [ ] 2. Two\n- [ ] 3. Three\n- [ ] 5. Five\n\n## Decisions\n")
    s = one(tmp, phase="execute")
    check("solo tasks: ids, status and the first open item runs",
          [(t["id"], t["status"]) for t in s["tasks"]], [("1", "done"), ("2", "in_progress"), ("3", "todo"), ("5", "todo")])
    check("solo tasks: a chain of deps", [t["deps"] for t in s["tasks"]], [[], ["1"], ["2"], ["3"]])
    check("solo tasks: the plan step is the plan text, a missing one is empty", [t["plan"] for t in s["tasks"]], ["plan one", "plan two", "", ""])
    check("solo tasks: no model and no backticks", (s["tasks"][1]["model"], s["tasks"][0]["title"]), (None, "One a"))
    check("solo tasks: no open item runs before Build", [t["status"] for t in one(tmp, phase="plan")["tasks"]], ["done", "todo", "todo", "todo"])
    check("solo tasks: none run while the step waits", "in_progress" in [t["status"] for t in one(tmp, phase="execute", phase_status="awaiting_approval")["tasks"]], False)
    put(log, "## Todo\n- [ ] one\n- [x] two\n")
    check("solo tasks: items with no number count by place", [(t["id"], t["status"]) for t in one(tmp, phase="execute")["tasks"]],
          [("1", "in_progress"), ("2", "done")])
    put(log, "## Plan\n### Prompt 0: Zero\nplan zero\n### Prompt 1: One\nplan one\n#### Step 2: Two\nplan two\n\n## Todo\n"
             "- [x] Step 0: Zero `a`\n- [ ] Step 1: One\n- [ ] Step 2: Two\n")
    s = one(tmp, phase="execute")
    check("solo tasks: Step N items give the number and a clean title", [(t["id"], t["title"], t["status"]) for t in s["tasks"]],
          [("0", "Zero a", "done"), ("1", "One", "in_progress"), ("2", "Two", "todo")])
    check("solo tasks: a list that starts at Step 0 shows the plan of its own step", [t["plan"] for t in s["tasks"]], ["plan zero", "plan one", "plan two"])
    put(log, "## Plan\n#### Step 0: Zero\nplan zero\n#### Step 1: One\nplan one\n#### Step 2: Two\nplan two\n\n## Todo\n"
             "- [x] Step 0 \u2014 Zero\n- [ ] Step 1 - One\n- [ ] **2. Two** more text\n- [ ] **3. Three**\n")
    s = one(tmp, phase="execute")
    check("solo tasks: dash and bold forms give the number and a clean title", [(t["id"], t["title"]) for t in s["tasks"]],
          [("0", "Zero"), ("1", "One"), ("2", "Two more text"), ("3", "Three")])
    check("solo tasks: the dash forms show the plan of their own step", [t["plan"] for t in s["tasks"]], ["plan zero", "plan one", "plan two", ""])
    put(log, "## Todo\n- [ ] 2. two\n- [ ] extra\n- [ ] 3. three\n")
    ids = [t["id"] for t in one(tmp, phase="execute")["tasks"]]
    check("solo tasks: an item with no number gets an id of its own", (len(set(ids)), ids[0], ids[2]), (3, "2", "3"))
    check("solo tasks: no item depends on itself", [t["id"] in t["deps"] for t in one(tmp, phase="execute")["tasks"]], [False] * 3)
    put(log, "## Plan\n#### Step 3: C\nplan c\n#### Step 3.5: D\nplan d\n\n## Todo\n- [x] **3. C** `a/**/b`\n- [ ] **3.5. D**\n- [ ] extra\n")
    check("solo tasks: a path keeps its **, and 3.5 is a number with its own plan",
          [(t["id"], t["title"], t["plan"]) for t in one(tmp, phase="execute")["tasks"]],
          [("3", "C a/**/b", "plan c"), ("3.5", "D", "plan d"), ("n3", "extra", "")])
    put(log, "## Plan\nx\n")
    check("solo tasks: no Todo list gives none", one(tmp, phase="execute")["tasks"], [])
    os.remove(log)
    check("solo tasks: no session log gives none", one(tmp, phase="execute")["tasks"], [])
finally:
    shutil.rmtree(tmp, ignore_errors=True)

# The bug-fix log has no state file.
tmp = tempfile.mkdtemp()
try:
    bug = os.path.join(tmp, ".bf", "sessions", "20260101T100000-bug-fix-session-log.md")

    def fix(**blocks):
        order = ["Symptoms", "Hypotheses", "Root Cause", "Solutions", "Plan", "Decisions", "Execution", "Siblings", "Summary"]
        put(bug, "".join("## %s\n%s\n\n" % (b, blocks.get(b.replace(" ", "_"), "")) for b in order if b != "Summary" or "Summary" in blocks))
        got = solos(tmp)
        return got[0] if got else None

    s = fix(Symptoms="It `fails`\nmore")
    check("bug-fix: chain and the first step now", ([x["name"] for x in s["steps"]], at(s)),
          (["Investigate", "Diagnose", "Design", "Plan", "Build", "Similar bugs", "Summary"], [("Investigate", "now")]))
    check("bug-fix: name, goal, no tasks", (s["run"], s["goal"], s["tasks"], s["solo"]), ("solo: bug-fix 20260101T100000", "It fails", [], True))
    check("bug-fix: the step after the last filled block", at(fix(Symptoms="x", Hypotheses="h", Root_Cause="r")), [("Design", "now")])
    check("bug-fix: Plan filled gives Build", at(fix(Symptoms="x", Hypotheses="h", Root_Cause="r", Solutions="s", Plan="p")), [("Build", "now")])
    check("bug-fix: Build stays while Siblings is empty", at(fix(Symptoms="x", Plan="p", Execution="step 1 pass")), [("Build", "now")])
    check("bug-fix: Execution with no Plan text is still Build", at(fix(Symptoms="x", Execution="step 1")), [("Build", "now")])
    check("bug-fix: Siblings filled gives Summary", at(fix(Symptoms="x", Plan="p", Execution="e", Siblings="none")), [("Summary", "now")])
    check("bug-fix: a Summary block ends it", fix(Symptoms="x", Summary="done"), None)
    old = time.time() - 13 * 3600
    os.utime(bug, (old, old))
    put(bug, open(bug).read())
    os.utime(bug, (old, old))
    check("bug-fix: a log older than 12 hours is skipped", solos(tmp), [])
    bug2 = os.path.join(tmp, ".bf", "sessions", "20260102T100000-bug-fix-session-log.md")
    put(bug2, "## Symptoms\nnewer\n")
    check("bug-fix: the newest log counts", [s["goal"] for s in solos(tmp)], ["newer"])
    put(bug2, "## Symptoms\nnewer\n## Summary\nfixed\n")
    check("bug-fix: the newest log has a Summary: none, not the older one", solos(tmp), [])
finally:
    shutil.rmtree(tmp, ignore_errors=True)

# Checkouts, commits and the run list.
tmp = tempfile.mkdtemp()
try:
    repo, wt = os.path.join(tmp, "repo"), os.path.join(tmp, "wt")
    os.makedirs(repo)
    dashboard.git("init", "-q", "-b", "main", cwd=repo)
    git_in(repo, "commit", "-q", "--allow-empty", "-m", "base")
    for i in (1, 2):
        git_in(repo, "commit", "-q", "--allow-empty", "-m", "late %d" % i)
    team_dir = os.path.join(repo, ".bf", "team")
    os.makedirs(team_dir)
    bstate(repo, slug="main-work", phase="execute", updated_at="2026-01-01T10:00:00+00:00")
    check("log: no remote gives an empty log", solos(repo)[0]["log"], [])
    dashboard.git("update-ref", "refs/remotes/origin/main", "HEAD~2", cwd=repo)
    dashboard.git("symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main", cwd=repo)
    s = solos(repo)[0]
    check("log: commits since the merge base, oldest first", [(e["cmd"], e["text"]) for e in s["log"]], [("commit", "late 1"), ("commit", "late 2")])
    check("cache: a branch named log gets its own answer", type(dashboard.live(os.path.realpath(repo), "log")).__name__, "dict")
    dashboard.git("worktree", "add", "-q", "-b", "other", wt, cwd=repo)
    bstate(wt, slug="wt-work", updated_at="2026-01-01T11:00:00+00:00", phase="verify")
    got = solos(repo)
    check("checkouts: the main one and a linked worktree, newest first", [(s["run"], s["steps"][4]["status"]) for s in got], [("solo: wt-work", "now"), ("solo: main-work", "planned")])
    bstate(wt, slug="main-work", updated_at="2026-01-01T11:00:00+00:00")
    check("checkouts: two with one name get the folder name", sorted(s["run"] for s in solos(repo)), ["solo: main-work", "solo: main-work (wt)"])

    # A team developer is not solo work. The main checkout always is.
    dev = os.path.join(tmp, "dev")
    dashboard.git("worktree", "add", "-q", "-b", "team/x/1", dev, cwd=repo)
    bstate(dev, slug="dev-work")
    put(os.path.join(dev, ".bf", "sessions", "20260101T100000-bug-fix-session-log.md"), "## Symptoms\ndev\n")
    check("a team developer is no solo work, for the build state and for the bug-fix log",
          sorted(s["run"] for s in solos(repo)), ["solo: main-work", "solo: main-work (wt)"])
    dashboard.git("checkout", "-q", "-b", "team/y/2", cwd=repo)
    check("the main checkout is kept on a team branch", "solo: main-work" in [s["run"] for s in solos(repo)], True)
    dashboard.git("checkout", "-q", "main", cwd=repo)
    dashboard.git("worktree", "remove", "--force", dev, cwd=repo)
    dashboard.git("branch", "-q", "-D", "team/x/1", cwd=repo)
    dashboard._live_cache.clear()
    check("live keeps one answer per base", (dashboard.live(repo, "HEAD~1")["commits"], dashboard.live(repo, "HEAD~2")["commits"]), (1, 2))

    # The run list and the default run.
    def board(name, ts, tasks="[]"):
        put(os.path.join(team_dir, name, "board.json"), '{"tasks": %s}' % tasks)
        put(os.path.join(team_dir, name, "events.jsonl"), json.dumps({"ts": ts, "cmd": "init", "changes": {}}) + "\n")
    bstate(wt, slug="wt-work", updated_at="2026-01-01T11:00:00+00:00")
    os.remove(os.path.join(repo, ".bf", "sessions", "build-state.json"))
    dashboard._live_cache.clear()
    got = dashboard.state(team_dir, None)
    check("no team run: the solo entry opens", (got["run"], got["solo"], [r["name"] for r in got["runs"]]), ("solo: wt-work", True, ["solo: wt-work"]))
    board("old", "2026-01-01T09:00:00Z")
    put(os.path.join(team_dir, "current"), "old\n")
    dashboard._live_cache.clear()
    got = dashboard.state(team_dir, None)
    check("newer solo work than the current run: solo opens", (got["run"], [r["name"] for r in got["runs"]]), ("solo: wt-work", ["solo: wt-work", "old"]))
    board("old", "2026-01-01T10:50:00Z")
    check("solo work newer by 10 minutes: the live team run stays", dashboard.state(team_dir, None)["run"], "old")
    board("old", "2026-01-01T10:30:00Z")
    check("solo work newer by exactly 30 minutes: the live team run stays", dashboard.state(team_dir, None)["run"], "old")
    board("old", "2026-01-01T10:29:00Z")
    check("solo work newer by more than 30 minutes: solo opens", dashboard.state(team_dir, None)["run"], "solo: wt-work")
    board("old", "2026-01-01T10:50:00Z")
    put(os.path.join(team_dir, "old", "brief.md"), "- Run: finished\n")
    check("a finished team run gives way to newer solo work at once", dashboard.state(team_dir, None)["run"], "solo: wt-work")
    os.remove(os.path.join(team_dir, "old", "brief.md"))
    put(os.path.join(team_dir, "current"), "")
    board("old", "2026-01-01T10:50:00Z")
    check("no current run: an open run is no live current run, the newest activity wins", dashboard.state(team_dir, None)["run"], "solo: wt-work")
    put(os.path.join(team_dir, "current"), "old\n")
    board("old", "2026-01-01T09:00:00Z")
    check("a run asked for wins", (dashboard.state(team_dir, "old")["run"], dashboard.state(team_dir, "old")["runs"][0]["name"]), ("old", "solo: wt-work"))
    board("old", "2026-01-01T12:00:00Z")
    check("a newer current run opens", dashboard.state(team_dir, None)["run"], "old")
    check("a solo entry asked for", dashboard.state(team_dir, "solo: wt-work")["solo"], True)
    check("a solo entry that ended falls back to the default", dashboard.state(team_dir, "solo: gone")["run"], "old")
    check("a solo entry shown that ended falls back to a live team run", dashboard.state(team_dir, "", "solo: gone")["run"], "old")
    put(os.path.join(team_dir, "old", "brief.md"), "- Run: finished\n")
    check("a solo entry that ended, a finished team run on disk: the empty answer",
          [dashboard.state(team_dir, "solo: gone").get("empty"), dashboard.state(team_dir, "", "solo: gone").get("empty")], [True, True])
    check("a fresh page still opens the finished team run", dashboard.state(team_dir, None)["run"], "old")
    check("a team run asked for by name is still shown", dashboard.state(team_dir, "old")["run"], "old")
    check("a solo entry shown that still exists is no ended work", dashboard.state(team_dir, "", "solo: wt-work").get("empty"), None)
    os.remove(os.path.join(team_dir, "old", "brief.md"))
    put(os.path.join(team_dir, "current"), "bad\n")
    put(os.path.join(team_dir, "bad", "board.json"), "{nope")
    put(os.path.join(team_dir, "bad", "events.jsonl"), json.dumps({"ts": "2026-01-01T12:30:00Z", "cmd": "init", "changes": {}}) + "\n")
    check("an unreadable current run still waits for its files", "error" in dashboard.state(team_dir, None), True)
    put(os.path.join(team_dir, "bad", "events.jsonl"), json.dumps({"ts": "2026-01-01T10:30:00Z", "cmd": "init", "changes": {}}) + "\n")
    check("an unreadable current run that is older gives way to solo work", dashboard.state(team_dir, None)["run"], "solo: wt-work")
    shutil.rmtree(os.path.join(team_dir, "bad"))
    os.remove(os.path.join(wt, ".bf", "sessions", "build-state.json"))
    dashboard._live_cache.clear()
    put(os.path.join(team_dir, "current"), "old\n")
    check("no solo work: the team run as before", (dashboard.state(team_dir, None)["run"], "solo" in dashboard.state(team_dir, None)), ("old", False))
finally:
    shutil.rmtree(tmp, ignore_errors=True)

# The view does not jump between two solo entries.
tmp = tempfile.mkdtemp()
try:
    def entry(name, last):
        return {"run": name, "last": last}
    two = lambda a, b: dict((e["run"], e) for e in sorted([a, b], key=lambda e: e["last"], reverse=True))
    pick = lambda solos_, shown: dashboard.default_run(tmp, [], solos_, shown)[1]["run"]
    a, b = entry("solo: a", "2026-01-01T10:00:00+00:00"), entry("solo: b", "2026-01-01T10:10:00+00:00")
    check("two solo entries: the newest opens when nothing is shown", pick(two(a, b), ""), "solo: b")
    check("two solo entries: the one shown stays when the other is newer by 10 minutes", pick(two(a, b), "solo: a"), "solo: a")
    b["last"] = "2026-01-01T10:30:00+00:00"
    check("two solo entries: the one shown stays at exactly 30 minutes", pick(two(a, b), "solo: a"), "solo: a")
    b["last"] = "2026-01-01T10:31:00+00:00"
    check("two solo entries: the newer one takes the page after more than 30 minutes", pick(two(a, b), "solo: a"), "solo: b")
    check("two solo entries: a name that is not an entry changes nothing", pick(two(a, b), "solo: gone"), "solo: b")
finally:
    shutil.rmtree(tmp, ignore_errors=True)

# The base of the log is the one changed-packages.sh names.
tmp = tempfile.mkdtemp()
try:
    r2 = os.path.join(tmp, "r2")
    os.makedirs(r2)
    dashboard.git("init", "-q", "-b", "main", cwd=r2)
    for m in ("base", "mid", "tip"):
        git_in(r2, "commit", "-q", "--allow-empty", "-m", m)
    bstate(r2, phase="execute")
    log_of = lambda: [e["text"] for e in solos(r2)[0]["log"]]
    check("base: local main when nothing else exists", log_of(), [])
    dashboard.git("checkout", "-q", "-b", "feat", cwd=r2)
    dashboard.git("update-ref", "refs/heads/main", "HEAD~2", cwd=r2)
    check("base: local main", log_of(), ["mid", "tip"])
    dashboard.git("update-ref", "refs/heads/master", "HEAD~1", cwd=r2)
    dashboard.git("branch", "-q", "-D", "main", cwd=r2)
    check("base: local master when main is missing", log_of(), ["tip"])
    dashboard.git("update-ref", "refs/remotes/origin/master", "HEAD~2", cwd=r2)
    check("base: origin/master before local master", log_of(), ["mid", "tip"])
    dashboard.git("update-ref", "refs/remotes/origin/main", "HEAD~1", cwd=r2)
    check("base: origin/main before origin/master", log_of(), ["tip"])
    dashboard.git("update-ref", "refs/remotes/origin/dev", "HEAD", cwd=r2)
    dashboard.git("symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/dev", cwd=r2)
    check("base: origin/HEAD before everything", log_of(), [])
    dashboard.git("symbolic-ref", "--delete", "refs/remotes/origin/HEAD", cwd=r2)
    for ref in ("refs/remotes/origin/main", "refs/remotes/origin/master", "refs/remotes/origin/dev", "refs/heads/master"):
        dashboard.git("update-ref", "-d", ref, cwd=r2)
    check("base: none gives an empty log", log_of(), [])
    check("base: none gives no commit count", dashboard.live(r2, "")["commits"], 0)
finally:
    shutil.rmtree(tmp, ignore_errors=True)

# No work at all has its own key. start makes the team folder only when it may start.
tmp = tempfile.mkdtemp()
try:
    team_dir = os.path.join(tmp, ".bf", "team")
    os.makedirs(team_dir)
    dashboard._live_cache.clear()
    got = dashboard.state(team_dir, None)
    check("no work at all: the empty key, a text for teams and solo work, no runs",
          (got.get("empty"), "team run or solo work" in got["error"], got["runs"]), (True, True, []))
    off = dashboard.start(os.path.join(tmp, "x", ".bf", "team"), {"BF_TEAM_DASHBOARD": "off"}, create=True)
    check("a disabled start makes no folder", (os.path.exists(os.path.join(tmp, "x")), off["url"]), (False, ""))
    put(os.path.join(tmp, "file"), "x")
    bad = dashboard.start(os.path.join(tmp, "file", ".bf", "team"), {}, create=True)
    check("a failed makedirs gives no url and the real reason", (bad["url"], "Errno" in bad["reason"]), ("", True))
    check("no create flag: no folder, as before", dashboard.start(os.path.join(tmp, "y"), {})["reason"], "no team folder")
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
        self.last_seen = self.idle_from = 1000.0

    def shutdown(self):
        self.stopped = True


def watched(brief, jumps, solo=False, current="r", polled=False):
    tmp = tempfile.mkdtemp()
    try:
        team_dir = os.path.join(tmp, ".bf", "team")
        for name, body in (("dashboard.json", '{"port": 7}'), ("current", current), ("r/brief.md", brief)):
            put(os.path.join(team_dir, name), body)
        if solo:
            bstate(tmp)
        server, real = Server(team_dir), dashboard.time
        if polled:
            server.last_seen = float("inf")  # a tab keeps asking, so only the over limit can stop it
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
check("solo work keeps the server beside a finished run", watched("- Run: finished\n", [0, 0, 0, 0], solo=True, polled=True).stopped, False)
check("solo work keeps the server with no team run", watched("", [0, 0, 0, 0], solo=True, current="", polled=True).stopped, False)
check("a finished run with a tab open stops the server", watched("- Run: finished\n", [0, 0, 0, 0], polled=True).stopped, True)
real_solo = dashboard.solo_runs
dashboard.solo_runs = lambda root: 1 / 0
try:
    check("a fault in the solo read does not kill the watch thread", watched("", [0, 0, 0, 0], current="", polled=True).stopped, True)
finally:
    dashboard.solo_runs = real_solo
check("no team run and no solo work stop the server", watched("", [0, 0, 0, 0], current="", polled=True).stopped, True)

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
    real = (dashboard.probe, dashboard.browser_command, dashboard.subprocess.Popen)
    try:
        with open(os.path.join(tmp, "dashboard.json"), "w") as f:
            f.write('{"port": 7}')
        health = {"app": "bf-team-dashboard", "team_dir": os.path.realpath(tmp),
                  "scripts": os.path.realpath(dashboard.HERE), "seen": seen}
        dashboard.probe = lambda port: health
        dashboard.browser_command = lambda env, platform, which=None: ("open", "")
        dashboard.subprocess.Popen = lambda cmd, **kw: None
        return dashboard.start(tmp, {})["opened"]
    finally:
        dashboard.probe, dashboard.browser_command, dashboard.subprocess.Popen = real
        shutil.rmtree(tmp, ignore_errors=True)


check("a page that has not polled for a while gets a second tab", start_with(dashboard.REOPEN_AFTER + 1), True)
check("a server that no page asked yet gets a tab", start_with(None), True)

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
