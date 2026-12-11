---
name: coding-standards
description: >
  Coding conventions: stack-neutral core plus packs (jvm, node, go, rust). Load when a
  subtask changes application source in any language (core only if no pack matches);
  skip for docs-, config- or IaC-only work. Triggers: "coding standards", "style guide".
---

# Coding Standards

Core rules for every stack; stack-specific rules live in packs under `references/`.

> **Scope:** application source in any language. Not for infrastructure-as-code (Dockerfile, Helm, Terraform, CI YAML); `infra` uses the Infra Checklist from `impl-protocol`. Docs-only or config-only subtasks load nothing.

## Override order

Highest first:

1. The project's `AGENTS.md` / `CLAUDE.md`.
2. `CODING-STANDARDS.md` in the repo root (template: `references/project-override.example.md`): `<ID>: off` (rule not applied, status `OFF (project)`), `R7: <n>` (max function lines; the 4-param limit stays), `R14: <n>` (max line length), `P-CS1…` additions (extra rules, gated like any ID). If it and a formatter config set the same limit, `CODING-STANDARDS.md` wins.
3. Formatter/linter configs: `.editorconfig`, checkstyle, spotless/ktlint, eslint, prettier, biome, `.golangci.yml`, `rustfmt.toml`, `clippy.toml`. A rule such a config enforces is **BY TOOL**: run the tool, do not re-apply the rule by hand.
4. This skill.

## Phase 0 — Discovery (R13, before any code)

1. Read 2–3 existing files next to the target file.
2. Read the configs and the override file from the order above.
3. Select packs: run `ai-stack --files <target files or subtask files>` (ids `jvm`, `node`, `go`, `rust`) and read only the matching `references/stack-<id>.md`. Fallback when `ai-stack` is unavailable: match build file or extension with the router table.
4. No pack matches (`none`) but a changed file is application source (e.g. `.py`, `.sh`, `.cs`, `.rb`, `.php`, or a pack language with no build file): apply the core rules only, read no pack. R1, R2, R3, R6 then follow the project's formatter and sibling files and are not gated. Only docs, config and IaC files mean nothing to apply.

```text router-table
jvm	pom.xml,build.gradle,build.gradle.kts,settings.gradle,settings.gradle.kts	.java,.kt,.kts,.groovy
node	package.json	.ts,.tsx,.js,.jsx,.mjs,.cjs,.mts,.cts
go	go.mod	.go
rust	Cargo.toml	.rs
```

## Core rules

- **R1, R2, R3, R6** — formatting, naming, field order, imports: defined per stack pack. A formatter/linter config for the rule makes it BY TOOL.
- **R4** — Errors: never swallow; typed errors with context; log once at the boundary; fail fast with early validation.
- **R5** — Logging: use the project logger, never print debugging; correct level (`error` needs attention, `warn` degraded, `info` business events, `debug` diagnostics); structured key-value context; no secrets or PII.
- **R7** — Functions: single responsibility; default max 30 lines and 4 params (use an options object beyond that); early returns (error cases first, happy path unindented); prefer pure functions. Limits are overridable.
- **R8** — Comments: why, not what; every TODO carries a ticket reference, e.g. `TODO(TICKET-123)`; keep docs on public API.
- **R12** — Workflow: follow the project's commit format, branch naming, migration tooling and module declarations (discover from `AGENTS.md`, contributing docs, CI, history; see `dev-workflow` and `ai-commit-check`).
- **R13** — Discovery done (Phase 0); project patterns beat this skill.
- **R14** — Line length: the formatter or `.editorconfig` value, default 120. Imports and URLs exempt.
- **R15** — Static analysis, all stacks: discover the linters, analyzers and type checks the project defines (build files, CI config), run every one that applies to the changed code, zero violations.

Examples:

```text
R4  BAD   catch (e) { /* ignore */ }      throw new Error('failed')
    GOOD  throw new ValidationError('Invalid value: ' + value, { field: 'value' })
    GOOD  if (!item.id) throw new ValidationError('id is required')   // fail fast, happy path unindented
R5  BAD   logger.error('Started processing')   logger.info('item: ' + id)   logger.debug('Auth', { token })
    GOOD  logger.info('Processing item', { id })   logger.debug('Auth token present', { tokenPresent: !!token })
R7  BAD   process(a, b, c, d, e)         GOOD  process(a, b, { c, d, e })
R8  BAD   // Loop through items          // TODO: fix this later
    GOOD  // Retry 3 times: downstream API returns transient 503s under load      // TODO(TICKET-456): switch to events
R14 BAD   one 130-char call            GOOD  wrapped at argument boundaries, one per line
```

## ⛔ STOP gate

Do not respond until every item is resolved. List the core IDs, the IDs of the packs you applied and every `P-CS*` ID from `CODING-STANDARDS.md`, each as one of:

`PASS` | `FIX APPLIED — <what>` | `OFF (project)` | `BY TOOL (<config>)` | `N/A — <reason>`

Core IDs: R4, R5, R7, R8, R12, R13, R14, R15. Pack IDs: R1, R2, R3, R6 and `<id>-cs-<n>` from each applied pack (a pack may define a rule as N/A). Core-only work lists just the core IDs and `P-CS*`. Check every changed declaration and call by eye; a passing linter does not cover rules without a tool.
