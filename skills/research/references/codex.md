# Codex researchers

Read this for every standalone `--deep` run without `--no-codex`, together with `deep.md`. You still plan, compare, verify and write. Codex only gathers, on GPT Astra.

## Before Phase 2

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/research/scripts/codex-research.sh" --check
```

On any `status` other than `ok`, say why in one line and go on with Claude researchers only. Do not stop, and do not ask.

## Phase 2 — Who takes which sub-question

- `github` and `local` sub-questions stay with Claude. The Codex sandbox has no network for `gh`, and code must not leave this machine.
- Each **key** `web` sub-question goes to one Claude agent **and** one Codex researcher. Neither sees the other's answer.
- Split the other `web` sub-questions between the two, about half each.
- A sub-question that makes no sense without private details stays with Claude.
- With no `web` sub-question for Codex, run on Claude only and say so.

Mark each plan line with who takes it, for example `[web, key: claude + codex]` or `[web: codex]`.

## Phase 3 — Gather

Write one prompt file per Codex researcher with the Write tool: `<data folder>/round-<r>-codex-<n>-<short-topic>.prompt.txt`. Use the prompt from `deep.md` with these changes:

- Drop the file path, the "Return the file path" line and the `prose.md` line. End with: `Your final message is the JSON object only.`
- Remove everything private: code, internal names, customer data, file paths, and the usecase when it names a person, a company plan or an unreleased product. Describe the usecase in general words.

Start each one with `run_in_background: true`, next to the Claude agents. **Set the Bash `description` to `Send a research question to OpenAI: <short topic>`.** The user sees it beside the command and in the permission prompt, so it is the notice that data leaves the machine.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/research/scripts/codex-research.sh" "<prompt file>" "<data folder>/round-<r>-codex-<n>-<short-topic>.json"
```

Wait for the Claude agents and the Codex runs before you compare. The script prints one JSON object:

| `code` | Handling |
|---|---|
| `failed`, `invalid_output` | Run it once more. If it fails again, give the sub-question to a Claude agent |
| `private_path` | Remove the path from the prompt and run it again |
| `model_rejected`, `usage_limit`, `logged_out`, `no_codex` | Give this and every later Codex sub-question to Claude agents. For `model_rejected`, suggest `codex update` in the final message |

A key sub-question that a Claude agent already covers does not need a replacement.

## Phase 4 — Compare and Repeat

- Compare the two answers to each key sub-question first. Where they disagree, that is a conflict, even when each one has a source.
- A fact that only one side found is not wrong. Treat it as thin when a key claim rests on it.
- In a repeat round, send a `web` conflict to a new Codex run. Give it both claims with their URLs, without saying which side found which. Everything else in the round goes to Claude agents.

## Phase 5 — Verify

Claude and Codex that cite the same page, or pages that repeat one source, are **one** source. Agreement between models is not evidence.

## Phase 6 — Report

- Add a `Found by` column to the Citations table: `claude`, `codex` or `both`.
- Add to Coverage: `- Codex: <n> runs, <n> failed, <new_tokens> new and <cached_tokens> cached tokens. Found only by Codex: <the claims that reached the report, or "nothing">`
