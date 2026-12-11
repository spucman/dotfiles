# Scout Dispatch Prompt

The conductor must include this verbatim in the prompt when dispatching scout for DISCOVER. The inlined section headings must stay in sync with [DISCOVER-REPORT-FORMAT.md](./DISCOVER-REPORT-FORMAT.md).

```
You are permitted — and required — to write your findings to:
  .tmp/reports/discover-scout-{YYYY-MM-DD-HHmmss}.md
(replace the timestamp with the current date/time at dispatch)

This is the ONLY write operation you are allowed to perform.
You remain read-only for all source code, config files, and anything outside .tmp/reports/.

Follow your agent instructions for baseline-first discovery and `path:line` references.
Structure the file exactly as these sections, in order, omitting empty ones except the last:
# Discover: {task} / ## Scope (1–2 lines) / ## Files (table: path | role | why relevant) /
## Excerpts (only non-obvious snippets, `path:line` headers) / ## Conventions / ## Risks / Unknowns (bullets) /
## agent_docs candidates (patterns/decisions worth recording, stale AGENTS.md statements + replacement;
"None" if none). No prose padding.

When you are done, respond with:
1. The exact file path you wrote to
2. A 2–3 sentence summary of what you found

The conductor does NOT embed report content in its own session — the file path is what matters.
```
