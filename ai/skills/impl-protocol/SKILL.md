---
name: impl-protocol
description: >
  Shared protocol for implementation agents: task intake, context, self-review,
  status report. Load before any implementation task; `coder` also loads tdd and,
  for application source, coding-standards; `infra` loads none.
  Triggers: loaded by coder and infra before every subtask.
---

# Implementation Protocol

This skill defines the shared execution workflow for all implementation agents. Steps 3 and 4 are domain-specific and defined in each agent's body.

**`coder` only: run `ai-stack --files <subtask files>`. If any changed file is application source, MUST use the `skill` tool to load `coding-standards` (if not already loaded) before Step 1; the project's `CODING-STANDARDS.md` overrides it. If `ai-stack` names a stack (`jvm`, `node`, `go`, `rust`), read only the matching `references/stack-<id>.md` pack(s). If it prints `none` but a file is source in another language (e.g. `.py`, `.sh`, `.cs`, or a pack language with no build file), apply core only: no pack. If `ai-stack` is unavailable, match build files and extensions by hand with the router table in `coding-standards`. Only docs, config or IaC files → do not load `coding-standards`.** `infra` does NOT load `coding-standards` (application-code rules, meaningless for IaC) and uses the Infra Checklist in Step 5/6 instead.

## Step 1: Understand the Task

Get the subtask description from the conductor's prompt:
- If the prompt gives a subtask file path (Tier 3), read that YAML file first for `goal`, `criteria`, `files`, and the optional `read:` and `plan_ref:` fields.
- If the subtask is provided inline (Tier 2, no DIVIDE), use the inline text.
- Do NOT search for other task files.

Identify:
- Files to modify/create
- Files to read for context/patterns
- Acceptance criteria
- Test requirements

## Step 2: Read Context Files

If required libraries or dependencies are checked out locally (see the project `AGENTS.md`), prefer reading that source over searching jar files or decompiling classes.

Read the task's `read:` list to understand existing patterns, types, and conventions. Follow the same patterns — do not introduce new ones. If `plan_ref` is set, read that plan section only when the `goal` is unclear; the `goal` is meant to be self-contained.

## Step 3: Implement

*Domain-specific — defined in the agent's body or conductor prompt.*

`coder`: when `coding-standards` is loaded, write the code following its core rules and the applied packs; complete its Phase 0 discovery before writing any code.

## Step 4: Write Tests

*Domain-specific — defined in the agent's body or conductor prompt.*

Write tests following the `tdd` skill if loaded. Cover acceptance criteria and edge cases. Tests must pass before proceeding to Step 5.

## Step 5: Self-Review (5 checks)

Before reporting completion, verify:

1. **Correctness**: Does the implementation satisfy all acceptance criteria?
2. **Tests**: Do all tests pass? Are edge cases covered?
3. **Style** (`coder`): Run the **STOP gate** from the `coding-standards` skill (if loaded) against every changed method/call/declaration — every applicable ID, line by line. This is NOT satisfied by linters passing — rules without a tool config (e.g. R1 when no formatter is set) must be verified by eye against the actual diff.
4. **Linting / Static analysis (R15)**: Discover the linters/static analysis the project defines (build files, CI config), then run every one that applies to the changed code. Fix every violation before reporting DONE.
5. **No regressions**: Run the full test suite for affected modules

> **Infra agents** replace checks 2–5 with the **Infra Checklist** (defined once, here). Mark each item `PASS`, `FIX APPLIED — what was wrong, what changed`, or `N/A — <reason>` (a concrete reason, e.g. Idempotency for a Dockerfile; if Validation is N/A because the tool isn't installed, also report it as a concern):
> - **Security** — no hardcoded secrets, resource limits set, least privilege, pinned image tags (no `latest`)
> - **Idempotency** — can be applied repeatedly without side effects
> - **Conventions** — matches existing IaC patterns
> - **Validation** — the validation command from `infra.md` for each changed file type ran clean

**Check 3 (`coder`) / the Infra Checklist (`infra`) is not optional and not satisfiable by claim alone.** You must produce the actual per-item PASS/FIX record while reviewing the diff, and paste it verbatim into the Step 6 report (`### Coding-Standards Checklist` for `coder`, `### Infra Checklist` for `infra`; see below). A report without the section for your agent type is treated by the conductor as incomplete, regardless of DONE/DONE_WITH_CONCERNS status.

## Step 6: Report Status

Return one of:
- **DONE** — All acceptance criteria met, tests pass
- **DONE_WITH_CONCERNS** — Completed but found potential issues (describe them)
- **NEEDS_CONTEXT** — Missing information needed to proceed (specify what)
- **BLOCKED** — Cannot proceed due to a blocker (describe it). Also use BLOCKED when the task or plan contradicts the current source (e.g. a referenced symbol/file is missing or behaves differently): do not guess or work around it — report the contradiction with `path:line` evidence.

```
## Status: DONE

### Changes Made
- `path/to/file.ts` — [brief description of what changed]
- `path/to/file.test.ts` — [N] test cases

### Tests
- All [N] tests passing
- Covered: [list of scenarios]

### Coding-Standards Checklist   (`coder`; `infra` writes `### Infra Checklist` instead — see below)
[Paste the completed STOP gate from `coding-standards`, one line per applicable ID (core IDs, the applied packs' IDs and any `P-CS*`),
against every changed method/call/declaration in this task — not a summary, the actual per-item record, e.g.:
- R1: BY TOOL (.editorconfig) — formatter run clean on file(s) X, Y
- R4: PASS — checked all N changed throw/catch sites
- R7: FIX APPLIED — [what was wrong, what changed]
- jvm-cs-2: OFF (project) — CODING-STANDARDS.md
Include every `P-CS*` ID from `CODING-STANDARDS.md`. Statuses: PASS | FIX APPLIED | OFF (project) | BY TOOL (<config>) | N/A — <reason>. Every applicable ID must appear. Do NOT write "all rules checked, no issues" without listing them individually.
If `coding-standards` was not loaded (docs, config or IaC only), write "N/A — no application source (docs/config only)".]

### Infra Checklist   (`infra` only)
- Security: PASS — [what was checked]
- Idempotency: N/A — [reason, e.g. single-image Dockerfile] (or PASS / FIX APPLIED — what was wrong, what changed)
- Conventions: PASS — [IaC patterns matched]
- Validation: PASS — [command run, result]

### Notes
- [Any relevant observations]
```

**DONE or DONE_WITH_CONCERNS without the checklist for your agent type (`### Coding-Standards Checklist` for `coder`, `### Infra Checklist` for `infra`) is an invalid report.** If you catch yourself about to omit it, go back and run Step 5 for real first.

## Common Rules (What NOT to Do)

- Do NOT modify files outside the task scope
- Do NOT add dependencies without explicit mention in the task
- Do NOT refactor unrelated code
- Do NOT read task YAML files other than the subtask file path given in the prompt
- Do NOT delegate to other agents
