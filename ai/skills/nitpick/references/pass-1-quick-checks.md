# Pass 1 — Quick Checks (Sections 1–7)

Read every changed file in full; for generated or vendored files (the `ai-changes` `class` column if available; else a generated/"DO NOT EDIT" marker, or a `generated/`, `gen/`, `build/`, `target/`, `vendor/`, `third_party/` path) read only the first 10 lines. Apply sections 1–7 only.

### 1. Scope Verification
- Flag a change the stated intent (plan, task, PR description, commits) does not cover, such as drive-by fixes — Suggestion, because it widens the review.
- Flag a planned item or acceptance criterion with no implementation — Important, `PROVEN (static)` by citing the plan item.
- Flag behavior the task or spec is silent on (such as unescaped output) as an Important finding, never a Critical candidate, because silence is not provable.

### 2. Correctness
- Flag off-by-one, race, null-deref or unsafe-cast logic when a concrete input triggers it — Critical candidate (PROVE decides).
- Flag unhandled edge cases (zero, max, negative, timezone/DST, money rounding, encoding) the code can receive — Important.
- Flag a behavior change the description does not mention — Important, because reviewers rely on it.

### 3. Tests
- Flag new behavior without a test, or a test whose assertions would still pass if the behavior broke (mocks replacing the unit under test) — Important.
- Flag a bug fix without a test that fails without it — Important; docs, config and pure refactors need none.
- Flag missing edge-case or error-path tests, flaky tests and unclear test names — Suggestion.
- Flag a class moved to another module whose test stayed behind — Important, because coverage goes stale.

### 4. Security
- Flag hardcoded secrets, injection (SQL, XSS, command), missing auth checks and sensitive data in logs — Critical candidate (PROVE decides).
- Flag missing validation at trust boundaries only (user, network, file input) — Important; internal callers need none.

### 5. Quality
- Flag needless complexity, unjustified abstractions, unfocused functions, nesting that guard clauses would flatten, re-implemented built-ins, magic numbers — Suggestion.
- Flag dead code and artifacts left after a replacement (old class, client, dependency) — Important, because they mislead readers.
- Flag comments touched or made stale by the change that no longer match the code — Suggestion.

### 6. Performance
- Flag N+1 queries, unbounded collections, O(n²) where a better bound is easy, missing indexes for new queries — Important.
- Flag unclosed resources and unremoved listeners, including on error paths without cleanup — Important.
- Flag avoidable frontend re-renders — Suggestion.

### 7. Conventions
- Read the project's conventions (AGENTS.md, CONTRIBUTING, lint config) and flag a violation — Suggestion; name the convention as `file:line` in the finding text, for example `AGENTS.md:6`.
- If the project has `CODING-STANDARDS.md`, apply its rules and cite their IDs; do not load the coding-standards skill.
- Skip what a linter or formatter enforces, because tooling reports it.

Output the Pass 1 checkpoint (template in SKILL.md) unless chained.
