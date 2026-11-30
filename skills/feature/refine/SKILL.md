---
name: refine
description: Lightweight Q&A to clarify scope and approach for quick-mode features. Produces a Q&A file that feeds directly into planning.
model: sonnet
disable-model-invocation: true
argument-hint: [idea description]
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first — it contains plugin-wide rules that apply to this skill.

Ask the user 2-5 focused questions to clarify scope and approach for a small change. This is the quick-mode alternative to the full brainstorm — no spec is generated, the Q&A feeds directly into the plan phase.

## Doc-sourced ideas

`bf:design` and `bf:gather` hand off with a `(Design doc: <path>)` or `(Requirements doc: <path>)` line at the end of the idea. When the idea has such a line, read that file before the first question. Treat what it settles as answered and ask only about gaps or conflicts in it. When the file is missing, say so and ask the user for the content (one question).

## Questions to ask

Ask questions one at a time, building on previous answers. A topic below may list two prompts — ask them in separate turns, never together. Focus on:

1. **Scope boundaries** — What exactly should change? What should NOT change?
2. **Edge cases** — Are there tricky scenarios to handle?
3. **Approach** — Do you have a preferred implementation approach, or should I decide?
4. **Acceptance criteria** — How will we know this is done?
5. **Complexity trade-off** (only when the idea names a speed or throughput goal): "Faster but more complex, or simpler but slower?" Ask it in its own turn, even when you stop early. This choice is expensive to undo after it is built and merged.

## Knowing when to stop

Stop early if:
- The idea is already clear and well-scoped (e.g., "fix the typo in X" needs 0-1 questions)
- The user confirms they've covered everything
- You have enough to produce a focused plan

Aim for 2-5 questions. Fewer is better if the idea is straightforward. Do **not** over-question small, obvious changes.

## Output

Once you have enough information, run the helper script to get state and artifact paths:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh"
```

Append a Q&A summary to `paths.qa` (= `paths.temp`) using `paths.block_qa` (`## QA`) as the block header. Follow the Block Writing Pattern from `plugin-main.md`. Content format:

```markdown
## QA

### Original Idea
<original idea text>

### Clarifications
**Q: <question>**
A: <answer>

**Q: <question>**
A: <answer>
```

Do **not** generate a spec or plan — that is handled by the plan phase.

Here is the idea:
$ARGUMENTS
