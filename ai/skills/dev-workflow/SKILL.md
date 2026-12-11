---
name: dev-workflow
description: >
  Development workflow conventions. Use whenever asked to implement a feature, fix a bug,
  work on a ticket, create a branch, stage, commit, push, or open a PR, and when
  planning (e.g. [[PLAN]]) any of these.
---

# Development Workflow

Follow these steps consistently — they prevent wasted work and broken branches.

> **Extension:** Project conventions always win (CI, commit hooks, `CONTRIBUTING`, `AGENTS.md`). A skill with the same ID (`dev-workflow`) installed later replaces this one.

---

## Before you start any implementation

Always do these steps in order before writing a single line of code:

1. **Identify the issue ID** — only if the project uses an issue tracker; ask if it's not clear from the context. If there's no ticket, omit it.
2. **Determine the task type** — feature or bugfix (normal flow, branching from and merging back to the base branch). For backports and hotfixes, if a backport/release skill is installed, use it instead.
3. **Check if you're already on the correct feature/bugfix branch, or if one already exists** — ask if unsure whether to reuse an existing branch or create a new one.
4. If a new branch is needed: switch to the base branch and pull latest. The base branch is the repo's default branch (`main` or `master` — check which the repo uses), or `dev` only if the repo has a long-lived `dev` branch, then create the task branch.

---

## Branch naming

`feature|bugfix/<KEY-123|123>-<3-6 lowercase hyphen words>`; omit the key if the project has no issue tracker.
Examples: `feature/PROJ-456-add-retention-policy-endpoint`, `bugfix/789-fix-null-pointer-in-config-load`.

---

## Commit message format

Conventional Commits header `type(scope)!: subject` (scope and `!` optional), a blank line before the body.
Types: `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `style`, `test`.
Body only for the *why*; ticket trailer (`refs: <ID>`) and `Co-authored-by:` only in the project's required format and order.
Example: `fix(config): handle null retention policy during startup`

Before committing, validate with `ai-commit-check "<msg>" [branch]` (also `-F <file>`); if the command is missing, apply these rules by hand.

---

## Before committing

Run the project's linter/formatter and unit tests in parallel — do not skip:

1. **Lint + unit tests** — run both simultaneously and wait for results.
2. Fix all lint violations and failing tests before committing. Never suppress warnings.
3. **Integration tests** — ask the user: *"Should I run the integration tests as well?"*
   - If **yes**: ask the user to start the project environment (e.g. Docker Compose, local DB, test containers), wait for confirmation it is up, then run the integration tests. All must pass.
   - If **no**: skip and proceed.
4. **Starting the service** - ask the user: *"Should I start the service as well?"*
   - If **yes**: ask the user to start the project environment (e.g. Docker Compose, local DB, test containers), wait for confirmation it is up, then start the service. It must start without failures - if environment variables are missing don't correct them -> give it as an output.
   - If **no**: skip and proceed.

Only commit once lint and unit tests are green (and integration tests if chosen).

---

## Before opening a PR

Only open a PR when the implementation is complete. Before pushing:

1. **Ask if a rebase is needed.**
2. Check surroundings — do not skip these:
   - **DB migrations**: schema changes need a migration following the project's migration tooling and naming
   - **Module/dependency wiring**: new packages or exposed APIs require updating any module descriptors or export lists the project uses
   - **Tests**: new logic needs unit tests; new endpoints need API test coverage
   - **Docs**: if the change is user-visible, check if docs need updating
3. Open a **draft PR** — only mark as ready once CI and the project's quality gates pass.
4. No merge commits — rebase + fast-forward or squash only (unless the project says otherwise).
5. PR description must reference the ticket, if the project uses one.

---

## Before merging

1. **Ask if a rebase is needed** — the base branch may have moved since the PR was opened.
2. **Ask if a rebase and squash is needed** - more than one commit was produced
3. When squashing/rebasing: if additional commits are only fixes or have identical messages, keep only the first commit message.
4. Verify the PR has at least one approval and all review comments are marked as resolved.
