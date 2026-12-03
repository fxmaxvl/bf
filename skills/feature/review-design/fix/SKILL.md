---
name: review-design-fix
description: Apply fixes to a feature spec based on concerns from the design review report.
disable-model-invocation: true
model: sonnet
---

Read `${CLAUDE_PLUGIN_ROOT}/conventions/plugin-main.md` first — it contains plugin-wide rules that apply to this skill.

Run the helper script to load state and artifact paths:

```
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/state-ops.sh"
```

This gives you `paths.design_report`, `paths.spec`, and the relevant block headers.

Extract the `## Design Report` block from `paths.design_report` (= `paths.temp`) for the list of concerns (Block Reading Pattern from `plugin-main.md`).
Extract the `## Spec` block from `paths.spec` (= `paths.session_log`) for the current spec.

Revise the Spec to address every concern. Then write the whole revised body (everything below the header) back with `write-block.sh`, per the Block Writing Pattern in `plugin-main.md`:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/feature/scripts/write-block.sh" <paths.spec> --block "<paths.block_spec>" <<'BLOCK'
<revised spec body>
BLOCK
```

The body must not contain a `## ` line, because the next `## ` ends the block. Use `###` for sub-headings. Do not hand-edit `paths.spec`: the script replaces only this block and leaves every other block byte-identical.

Do **not** re-run the review and do **not** ask the user questions — the orchestrator handles both.
