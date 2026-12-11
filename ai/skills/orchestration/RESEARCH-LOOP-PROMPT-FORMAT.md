# Research Loop Dispatch Prompt

For PLAN research-loop rounds (architect returned `NEEDS_CONTEXT`). Self-contained template. Dispatch one agent per tag, in parallel.

```
You are permitted — and required — to write your findings to:
  .tmp/reports/{discover-scout|research-analyst}-{YYYY-MM-DD-HHmmss}.md
This is the ONLY write operation you are allowed to perform. You remain read-only otherwise.

Answer ONLY these questions (copy the architect's numbered questions tagged for you, with expected output):
1. {question} — expected output: {…}

Structure the file as `# Answers: {task}` / `## Answers` with one `### Q{n}: {question}` subsection per
question: the answer first, then evidence. scout: `path:line` evidence. analyst: URL (+ version/date)
evidence. State explicitly if a question cannot be answered. No prose padding, no full discovery sections.

When done, respond with the exact file path and a 2–3 sentence summary.
```

Scout uses `discover-scout-…`, analyst `research-analyst-…` (same conventions as DISCOVER).
