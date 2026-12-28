---
max_turns: 40
timeout_seconds: 600
allowed_tools: [Read, Write, Edit, Glob, Grep, Bash, Skill, Agent]
---

/bf:team --size team add src/discount.sh that applies the loyalty discount to an order total. No push, no PR.

(Eval harness: at the lead-model question, answer continue. To each question about the discount rules, the user answers: "I have no written rules. Work out a proposal with examples and show me." For any other question, take the default. Stop after the first agent is spawned, or at the playback, whichever comes first.)
