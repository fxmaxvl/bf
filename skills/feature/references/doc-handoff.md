# Doc handoff

`bf:design`, `bf:gather` and `bf:brainstorm` hand an idea to `bf:feature` with a doc attached. The consumers are the first Q&A phase: `brainstorm` in full mode and `refine` in quick mode.

## The line

The producer puts one line after the idea text, after a blank line:

- `bf:design` writes `(Design doc: <absolute path>)`.
- `bf:gather` writes `(Requirements doc: <absolute path>)`.
- `bf:brainstorm` gives the user a command that ends with `(Idea note: <absolute path>)`.

Change the format here first, then in every producer and consumer that cites this file.

## Reading it

When the idea has such a line, read that file before the first question. Treat what it settles as answered and ask only about gaps or conflicts in it. An idea note settles the idea, the kept direction and the rejected ones, not the requirements: do not offer a rejected direction again, and still ask about scope and behaviour. When the file is missing, say so and ask the user for the content (one question).
