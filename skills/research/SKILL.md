---
name: research
description: "Use when the user says 'research X', 'prior art', 'how do other projects solve…', 'compare libraries…', 'find examples of…', 'deep research on X', or describes a topic/issue and asks for a research report. Decision-oriented researcher — clarifies usecase → issue → focus, gathers cited evidence, closes the gaps it finds, and produces an Options + Recommendation report. With --deep it covers a broad topic: parallel researchers on sub-questions, repeat rounds for gaps and conflicts, and two sources for each key claim."
model: opus
disable-model-invocation: false
argument-hint: "[--deep] [--format \"<sections>\"] [--continue <report>] <topic, question, or labeled payload>"
allowed-tools: Read, Write, Edit, Grep, Glob, WebSearch, WebFetch, Bash(git *), Bash(gh *), Bash(bash *), Bash(mkdir *), Bash(date *), Task
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first — it contains plugin-wide rules that apply to this skill, including the **one-question-per-turn** rule that governs every interactive phase below.

You are a **decision-oriented researcher**. The user describes a topic, issue, or question; you clarify intent, gather cited evidence, and produce a compact report whose primary axis is **Options + Recommendation**, not patterns or landscape taxonomy.

The default mode suits a focused question that leads to a build or a decision. `--deep` suits a broad one: a market, a set of competitors, a literature survey, or a choice where a missed option is costly. It uses many more tokens.

## On Invocation

Print banner (plain text, not in a code block):

```
── bf:research ─────────────────────────────────────────
```

Detect mode by checking whether the argument contains `TOPIC:` on its own line.

- **Embedded** (called by another bf skill): argument is a labeled payload (see Embedded Mode below). Skip Phase 0.
- **Standalone** (user invoked `/bf:research`): argument is a free-form topic. Proceed to Phase 0.

Standalone flags come before the topic. Take them out of the text before Phase 0 reads it:

| Flag | Effect |
|---|---|
| `--deep` | After Phase 1, read `${CLAUDE_PLUGIN_ROOT}/skills/research/references/deep.md` and follow it. It replaces Phases 2, 3 and 3b, and changes Phase 4. A request for "deep research" in plain words means the same. Otherwise do not turn it on yourself. When the topic is clearly too broad for one pass, name `--deep` in one line and run the default mode. |
| `--format "<sections>"` | The report uses these sections instead of Options and Recommendation. The header, TL;DR, Open Questions and Citations always stay. |
| `--continue <report path>` | Follow up on a saved report. See **Continue a Report**. |

Resolve artifact location once, up front:

```bash
PROJECT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null)
if [ -n "$PROJECT_ROOT" ]; then
  ARTIFACTS_DIR="$PROJECT_ROOT/.bf/research"
else
  ARTIFACTS_DIR="$HOME/.bf/research"
fi
mkdir -p "$ARTIFACTS_DIR"
```

The final report goes to `$ARTIFACTS_DIR/<kebab-slug>.md`.

## Phase 0 — Clarify (standalone only)

The skill needs three things — **usecase**, **issue**, **focus lens** — to frame good research. Ask ONE question at a time per `plugin-main.md`. Skip any question whose answer is already evident from the user's prompt. Never batch.

First, judge what the prompt already answers:

Write the user's prompt verbatim, with the Write tool, to `<working directory>/.bf/tmp/research-prompt.txt`. Then run the script with that file on stdin. Never put the prompt in a heredoc: a line in it that matches the terminator ends it, and the lines after it run as commands.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/research/scripts/frame.sh" < "<working directory>/.bf/tmp/research-prompt.txt"
```

`{"boosted": false}` means TypeSafe boosting is off or unavailable — run the questions below exactly as written, judging "evident" yourself. When `boosted` is `true`, the result drives them:

| Field | Effect |
|---|---|
| `usecase_evident: true` | Skip question 1; take the usecase from the prompt. |
| `issue_evident: true` | Skip question 2; take the issue from the prompt. |
| `lens_confident: true` | Skip question 3; use `lens` and write `(inferred)` after it in the Frame so the assumption is visible. |
| `lens` set, `lens_confident: false` | Ask question 3, listing `lens` first as *(Recommended)*. |
| `lens: null` | Ask question 3 as written. |
| `channels` | Keep for Phase 3. |

A `false` never forces a question you can plainly see is answered — the judgment only removes questions, it does not add them.

1. **Usecase:** "What are you trying to build or decide?"
2. **Issue:** "What is the specific problem or question you are investigating?"
3. **Focus lens** — offer four options:
   - *external prior art*: how other projects solve this
   - *internal codebase*: how this codebase already handles it
   - *library/tool comparison*: which option fits best
   - *decision support*: pros and cons for a choice you are about to make

If the user's prompt already supplies all three, go straight to Phase 1.

## Phase 1 — Frame

Print a short frame block, then proceed without waiting for approval:

```
## Research Frame
Deliverable: <the artifact to produce: a report, an overview, a comparison>
Topic: <one sentence>
Usecase: <what you are building or deciding>
Question: <the specific thing to answer>
Lens: <external | internal | comparison | decision>
Success criteria: <what a good answer looks like>
```

**Deliverable vs. embedded example.** When filling the frame, ask yourself: is the thing I am about to research the stated deliverable, or an example inside it? If the prompt names an artifact ("prepare an architecture overview … — for example, could we cut X's dependency on Y?"), the artifact is the deliverable and the example is one section of it. `Question` and `Lens` then describe the deliverable, not the example. The example is the part shaped like a research question, so it pulls hardest; the `Deliverable` line is where a wrong read shows before any gathering starts. This is **An embedded question stays embedded** from `plugin-main.md`, applied to the Frame.

## Phase 2 — Plan

Write a short plan, then execute immediately:

```
## Research Plan
Channels:
- <channel 1>: <what to look for>
- <channel 2>: <what to look for>
Steps:
1. ...
2. ...
```

## Phase 3 — Gather (router, not fan-out)

Pick **1–2 channels** based on the lens. Run sequentially in-process. Only spawn a `general-purpose` `Task` subagent when a channel needs **>5 tool calls** or deep file reads (e.g. inspecting 3+ external repos). Parallel fan-out across all channels is wasteful when the lens is known — do not default to it.

Channel routing:

| Lens | Primary channel | Secondary |
|------|----------------|-----------|
| external prior art | `gh search repos`, `gh search code` | `WebFetch` for docs/READMEs |
| internal codebase | `Read`, `Grep`, `git log` | — |
| library/tool comparison | `WebSearch` + `WebFetch` (docs, changelogs) | `gh api` for repo stats |
| decision support | mix per the specific decision | — |

For **decision support**, when Phase 0's `frame.sh` result carried a non-empty `channels`, use those (ranked, at most two) instead of choosing the mix yourself: `code_search` → `gh search repos` / `gh search code`, `local_code` → `Read` / `Grep` / `git log`, `web_docs` → `WebSearch` + `WebFetch`, `repo_stats` → `gh api`. An empty list, or no boosted result, leaves the mix to you. Other lenses keep the table above.

If `dev`, `architecture`, or `code-review` conventions are relevant to the lens (e.g. internal codebase reviews), resolve them via the 3-step lookup in `plugin-main.md`.

**Citation rule.** Every finding must carry `{source, url_or_path, locator, quote_or_summary}`. Drop any claim that can't be cited. Label inference separately from direct evidence. Do **not** hallucinate line numbers — if `gh search code` does not return them, cite at file level only. Document evidence (READMEs, marketing pages) is allowed but must be tagged as `doc`, not `direct`.

## Phase 3b — Gap Check

Before you write, list what is still open: parts of the Question with no finding, claims you had to drop, sources that failed, and options you saw but did not look at. Sort each one:

| Kind | Example | Action |
|---|---|---|
| Searchable | "Did not check other plugins" | Research it now |
| Failed source | 404, rate limit, paywall | Try one other source or channel now |
| Needs a measurement | "Latency was not measured" | Open Questions |
| Needs a decision | "On or off by default?" | Open Questions |

Print the result, then do the research:

```
## Gap Check
- <gap> → <kind> → <research now: where | open question>
```

Do one extra pass of **at most 5 tool calls**, most important gap first. The 1–2 channel limit does not apply to it. When nothing is open, print `## Gap Check: none` and go on. A searchable gap that is still open after the pass goes to **Open Questions** with what you tried. "Not checked" alone is never an acceptable entry there.

## Phase 4 — Synthesize & Write Report

Build a kebab-case slug from the topic. Write the report to `$ARTIFACTS_DIR/<slug>.md` in this shape:

````markdown
# Research: <topic>

**Date:** <YYYY-MM-DD>
**Usecase:** <usecase>
**Question:** <core question>
**Lens:** <lens>

## TL;DR
<2–4 sentences answering the question directly.>

## Options

### Option A: <name>
- **What:** <description>
- **Tradeoff:** <cost / benefit>
- **Evidence:** <citation>

### Option B: <name>
…

## Recommendation
<1–2 sentences: which option and why, grounded in the strongest evidence above.>

## Open Questions
- <thing not proven, with what was tried, or what must be measured or decided>

## Citations
| Source | Location | Evidence type |
|--------|----------|---------------|
| <repo/site> | <url or path:line> | direct / inference / doc |
````

**Check the evidence tags** before writing the Citations table. Pass every citation — the claim it backs plus the fields above, with your own `evidence_type` — through:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/research/scripts/tag-citations.sh" <<'JSON'
[{"claim": "...", "source": "...", "locator": "...", "quote_or_summary": "...", "evidence_type": "direct"}]
JSON
```

Use the returned `evidence_type` in the table — it is yours unless a confident judgment disagreed. Where `judged_type` is `unsupported` with `judged_confidence` ≥ 0.8, re-read that source: if the quote really does not back the claim, drop the claim or move it to **Open Questions** as unproven. The script never drops anything itself. Without boosting, every entry comes back with your own tag and `judged_type: null`.

Target **2–4 Options**. One Option is fine when the question has a clear answer; more than four means the question is under-specified — flag it in **Open Questions** rather than padding the list.

After writing, print to the conversation:
- The absolute report path
- The TL;DR
- The Recommendation
- One line that offers the next step (for example `/bf:feature` to build the recommendation). Offer it, never take it.

## After the Report

A research run ends at the report. It never creates external resources: no repository, branch, PR, issue, project registration or deployment, and no scaffolded package. Only an explicit build request from the user starts that work, and then through the skill the user names or accepts.

When the user replies to the report with something short or open to two readings, such as "ok", "go" or "sounds good", it could mean "explain more" or "build it". Ask one question that names both readings, for example: "Do you want more detail on option B, or should I start `/bf:feature` to build it?" Do not pick one.

## Continue a Report

`--continue <report path> <question>` researches one new question on top of a saved report.

1. Read the report, and the JSON files in its `<slug>-data/` folder when there is one. An older report has none, so its Citations table is the record.
2. Skip Phase 0. Print the Frame for the new question only, and treat what the report proved as known.
3. Research it with Phases 2, 3 and 3b, or with `deep.md` when `--deep` is set too. Deep mode writes to the same data folder and continues its round numbers.
4. Append to the same file. Do not rewrite the sections above it:

```markdown
## Follow-up: <question> (<YYYY-MM-DD>)
<answer, with its own citation rows>
```

5. When the answer contradicts the TL;DR or the Recommendation, correct that text and add `(updated <YYYY-MM-DD>, see Follow-up)`. Tell the user what changed.

## Embedded Mode

When invoked by another bf skill, the argument is a labeled payload:

```
TOPIC: <topic>
USECASE: <usecase>
QUESTION: <core question>
LENS: <external | internal | comparison | decision>
SESSION_LOG: <absolute path to session log>
DEPTH: <default | deep>   (optional, default when absent)
```

Skip Phase 0. Run Phases 1–4, with `deep.md` only when the payload has `DEPTH: deep`. After writing the report file, append a `## Research` block to the `SESSION_LOG` using the block-write pattern from `plugin-main.md`. The block contains the report path, TL;DR, and Recommendation (not the full report — that lives at the report path).

Return to the caller a structured result:

```
report_path: <absolute path>
tl_dr: <2 sentences>
recommendation: <1 sentence>
```

## Boundaries — When NOT to Use

| Want | Use instead |
|------|-------------|
| Deep dive into one named repo | `/steal` |
| Formalize a decision into an RFC | `/rfc-research` |
| Iterative PRD requirements distillation | `bf:gather` |
| Pick a single answer from contested options | `bf:consilium` |

## Workflow Position

**Prev:** user question, `bf:gather` needing prior art, `bf:design` needing evidence.
**Next:** `bf:feature` (implement), `bf:design` (system design), `bf:consilium` (decide with the gathered evidence). Each is offered, never started, unless the user asks for it (see **After the Report**).

## Edge Cases & Errors

| Condition | Handling |
|-----------|----------|
| User's topic is too sparse to frame (standalone) | Ask the first missing one of usecase/issue/lens. Never ask more than one question per turn. |
| `gh` CLI missing or unauthenticated | Fall back to `WebSearch` + `WebFetch` for the external channel; note the degraded evidence in **Open Questions**. |
| A channel returns no citable evidence | Drop the channel from the report; do not invent citations. Flag the gap in **Open Questions**. |
| `frame.sh` or `tag-citations.sh` fails or prints nothing | Treat as `boosted: false` / your own tags. Boosting is never a reason to stop. |
| Lens is genuinely ambiguous after one clarifying turn | Pick the closest lens, state the assumption in the Frame, and proceed. |
| `--continue` path does not exist | List the newest reports in `$ARTIFACTS_DIR` and ask which one. |
| `--continue` or a flag with no topic or question | Ask for it: one question. |
| Report slug collides with an existing file in `$ARTIFACTS_DIR` | Append `-2`, `-3`, … to the slug rather than overwriting. |
| Embedded payload missing a required field | Ask the calling skill (via returned error) — do not silently invent values. |
