# Pass 2 — Deep Analysis (Sections 8–12)

Re-read specific callees as tracing requires. Complete all 5 sections, then output the Pass 2 checkpoint. Keep the call-tracing output; PROVE's hunt derives hypotheses from it.

### 8. Control Flow & Error Contracts

**Tracing Protocol:** for every call site in changed lines, so a contract mismatch surfaces, identify the call site and line, read the callee if project-internal (as deep as the change needs, stopping at standard-library and framework boundaries), document what it returns or throws, and verify the caller handles every case. Output one tree per call; expand only ❌ or unclear calls:
```
Call: `someMethod()` at file:42
├─ Returns: Optional<Result> (can be empty)
├─ Throws: IoError (can fail)
└─ Caller handling: ✅ empty case checked / ❌ missing check — Critical candidate (PROVE decides)
```

- Flag a caller that mishandles a callee's null, empty or error return, or uses a result without a null guard when the call can return null (e.g. unwraps an optional unchecked; a guard in another function does not count) — Critical candidate (PROVE decides).
- Flag an error type the caller expects but the callee no longer raises, or one that now propagates unhandled (severity per Severity Classification) — Important.
- Flag a catch block that swallows an error (no log, rethrow or fallback) — Important.
- Flag a new guard clause (null check, early return) that narrows behavior with no justification, when the input already guarantees the property or callers see a silent change — Important; ask for a comment or test stating the intent.
- Flag shared state without a guard, async work not awaited, ignored future errors or missing cancellation — Important, because races surface only under load.
- Flag a remote call without a timeout, or retries that are unbounded or not idempotent — Important, because they hang or duplicate effects.
- Flag a wrapped error that drops the cause, or a message that omits what failed and what to do — Important.

### 9. Architecture & Layering

- Flag circular dependencies and layer bypasses — Important.
- Flag API-versioned objects reused in domain or persistence code — Important when they are identical; introduce a separate set despite some duplication.
- Flag complex business logic in a persistence class, or one heavily mocked in unit tests — Suggestion; prefer integration tests. A deleted unit test on a pure persistence class is no finding when integration tests cover it.
- Flag classes with different roles (DTOs, data objects, helpers) lumped in one package — Suggestion.
- Flag a test of an enum or constant set that asserts values but not the total count — Important, because silent additions go undetected.

### 10. Naming

- Flag a name that is ambiguous in context (e.g. `consumer` where the standard `Consumer` type is in scope) — Important; suggest a more explicit name.
- Flag a field or variable that departs from the agreed ubiquitous language — Suggestion.
- Flag a typo in a public-facing name (method, config key, log message) — Important, because it becomes API.

### 11. Visibility & Scope

- Flag a method or class used within a single class that is not private — Suggestion.
- Flag an unused method with no callers and no comment indicating future use — Important.

### 12. Configuration, Compatibility & Rollout

- Flag a renamed or deleted environment variable or config key with no migration story in the description — Important.
- Flag references left stale after a rename or removal (docs, scripts, CI, agent/skill files) — Important, `PROVEN (static)` by grep.
- Flag an API or wire change that breaks consumers without being noted — Important; a documented deliberate break is no finding.
- Flag a migration that is not reversible, ignores existing rows, depends on deploy order or is a one-way door — Important; apply only when the change has migrations.
- Flag a dependency that is unneeded, duplicate, inconsistent with the lockfile or left with unused imports — Important; send a large lockfile diff to a human. Apply only when dependencies change.
- Flag a feature-flag leak or broken developer workflow (setup, scripts, local run) — Important.
- Flag missing user-facing docs for a new env var, config key, event, CLI command or public API — Important.
- Flag constants "kept in sync manually" — Suggestion; extract one shared constant.
- Flag selection logic left behind when only one option remains, and dead config paths — Suggestion.

Output the Pass 2 checkpoint (template in SKILL.md) unless chained.
