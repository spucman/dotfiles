# Discover Report Format

Structure for scout findings in `.tmp/reports/discover-scout-{timestamp}.md`.

```markdown
# Discover: {task}

## Scope
[1–2 lines: what was investigated]

## Files
| Path | Role | Why relevant |
|------|------|--------------|

## Excerpts
### `path/to/file:line`
[only non-obvious snippets the architect cannot infer from a `path:line` reference]

## Conventions
[patterns, naming, test layout to follow; gaps vs. AGENTS.md/agent_docs only]

## Risks / Unknowns
- [bullet]

## agent_docs candidates
- [pattern/decision worth recording]
- Stale: "[AGENTS.md/agent_docs statement]" (`path:line` evidence) → [proposed replacement]
[Stage 5 consumes these. "None" if none]
```

`## Files` is the canonical feature index: one row per relevant file, no duplicate listings elsewhere.
AGENTS.md/agent_docs are the baseline — don't restate them. Omit empty sections except `agent_docs candidates`. No prose padding.

Keep in sync with the headings inlined in [SCOUT-PROMPT-FORMAT.md](./SCOUT-PROMPT-FORMAT.md).
