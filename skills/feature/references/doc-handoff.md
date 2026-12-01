# Doc handoff

`bf:design` and `bf:gather` hand an idea to `bf:feature` with a doc attached. The consumers are the first Q&A phase: `brainstorm` in full mode and `refine` in quick mode.

## The line

The producer puts one line after the idea text, after a blank line:

- `bf:design` writes `(Design doc: <absolute path>)`.
- `bf:gather` writes `(Requirements doc: <absolute path>)`.

Change the format here first, then in every producer and consumer that cites this file.

## Reading it

When the idea has such a line, read that file before the first question. Treat what it settles as answered and ask only about gaps or conflicts in it. When the file is missing, say so and ask the user for the content (one question).
