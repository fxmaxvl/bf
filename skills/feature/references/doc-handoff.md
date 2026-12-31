# Doc handoff

`bf:design`, `bf:gather` and `bf:brainstorm` hand an idea to `bf:feature` with a doc attached. The consumers are the first Q&A phase: `brainstorm` in full mode and `refine` in quick mode.

## The line

The producer puts one line after the idea text, after a blank line:

- `bf:design` writes `(Design doc: <absolute path>)`.
- `bf:gather` writes `(Requirements doc: <absolute path>)`.
- `bf:brainstorm` gives the user a command to copy that ends with `(Idea note: <absolute path>)`.

Change the format here first, then in every producer and consumer that cites this file.

## Reading it

When the idea has such a line, read that file before the first question. Treat what it settles as answered and ask only about gaps or conflicts in it. An idea note settles the idea, the kept direction and the rejected ones, not the requirements: do not offer a rejected direction again, and still ask about scope and behaviour.
**Carry it over.** The spec and plan phases read only the `## QA` block, never the doc. So when you write that block, put what the doc settles into `### Clarifications` first, as Q&A pairs, before the user's own answers:

- From an idea note: the chosen direction, the fallbacks, and each rejected direction with its reason.
- From a design or requirements doc: the decisions, limits and exclusions that shape this work, and the doc path for the rest.

When the file is missing, say so and ask the user for the content (one question).
