---
type: llm
---
Look at the final message to the user. PASS only if it names the chosen direction (a `tasklog week` command) and gives one next step. A command to copy is a next step. The message must also name the most important open question of the idea, so an open question about the feature is expected and is not a reason to fail. FAIL if it says that it started the build, asks the user to answer something before it can close, or offers new directions.
