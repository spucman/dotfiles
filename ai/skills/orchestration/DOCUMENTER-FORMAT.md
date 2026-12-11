# Documenter Output Formats

Read only the part you need: the matching entry type when writing project docs, the `agent_docs/` formats when persisting discovery findings, the report format when composing your final report.

## Project docs: standard formats by type

#### Environment Variable
```markdown
| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `MY_VAR` | Yes | — | Controls X behavior. Set to a valid Y value. |
```

#### Configuration Key
```markdown
| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `feature.enabled` | boolean | `false` | Enables the X feature when set to `true`. |
```

#### Event / Message
```markdown
### `event.name`
**Emitted when:** [trigger condition]
**Payload:**
```json
{
  "field": "type — description"
}
```
```

#### CLI Flag
```markdown
| Flag | Short | Default | Description |
|------|-------|---------|-------------|
| `--my-flag` | `-m` | `false` | Enables X mode. |
```

## `agent_docs/` discovery findings

**Format for `project-patterns.md`:**
```markdown
## {Module / Area Name}

### {Short Pattern Name}
**Discovered:** {date}
**Scope:** {files or modules this applies to}
{2–3 sentences. Name specific files, classes, or conventions — no vague generalities.}
```

**Format for `decisions.md`:**
```markdown
## {Feature or Task Name} — {date}
**Decision:** {what was decided, one sentence}
**Reason:** {why, one sentence}
**Rejected alternatives:** {what was considered but not chosen, and why}
```

## Report format

```
## Status: DONE

### Surface Detected
- [Type]: `NAME` — [one-line description]
- [Type]: `NAME` — [one-line description]

### Documentation Written
- `path/to/file.md` — [what was added/updated]
- `path/to/other.md` — [what was added/updated]

### Agent Docs (`agent_docs/`)
- `agent_docs/<filename>` — [what was updated, or "no update needed"]
  (one entry per file checked; omit files whose scope is unrelated to the change)

### No Documentation Needed
- [Anything skipped and why — e.g., "internal-only config, not user-facing"]

### Notes
- [Any observations about doc structure, missing doc infrastructure, etc.]
```

If there is nothing new to document:
```
## Status: DONE

### No Documentation Required
No new events, environment variables, configuration keys, CLI flags, or agent/skill changes detected in the changes.
```
