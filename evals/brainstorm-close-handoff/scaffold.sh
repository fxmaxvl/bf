#!/usr/bin/env bash
set -euo pipefail
git init -q -b main
printf '# Tasklog\n\nA command line tool that records what you worked on.\n' > README.md
git add README.md
git -c user.email=eval@example.com -c user.name=eval commit -q -m init
mkdir -p .bf/brainstorms
cat > .bf/brainstorms/weekly-summary.md <<'MD'
# A weekly summary for tasklog

**Date:** 2026-12-01
**Status:** exploring

## The idea
Tasklog users forget what they did by Friday. They want a short summary of the week that they can paste into a status mail, with no extra typing.

## Why it matters
"I spend half an hour each Friday to remember my own week."

## Directions
### Rejected
- **Email from a server:** nobody wants to run a server for this
### Not discussed
- **`tasklog week` command:** prints the summary of the last seven days in the terminal
- **Friday reminder:** a notification that asks for three highlights

## Weak points
- The entries may be too short to make a good summary: open
MD
