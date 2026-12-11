# Skill Catalog

Reference for all 15 skills in `ai/skills/`. Covers trigger conditions, which agents load each skill, key purpose, and the agent×skill loading matrix.

---

Skills are loaded on demand with the OpenCode `skill` tool (agents are told which skill ids to load in their dispatch prompt).

**Optional integration skills:** skills for a PR host, code-host CI, issue tracker, internal knowledge base or release/backport workflow are not part of this repo. Agents refer to them by role ("if a skill for X is installed, load it first"). Install into `~/.config/opencode/skills/`; a skill with the same ID as a generic one (`dev-workflow`, `coding-standards`, `nitpick`, …) replaces it. See `ai/README.md` → Extending.

## Quick Reference

| Skill | Loaded By | Purpose |
|-------|-----------|---------|
| `orchestration` | conductor | Full pipeline stage rules, gate protocol, skip conditions, error recovery |
| `dev-workflow` | conductor, scout, implementers | Branch naming, commit format, PR lifecycle (generic; project conventions win) |
| `impl-protocol` | coder, infra | Shared 6-step execution protocol for all implementers |
| `tdd` | coder | RED-GREEN-REFACTOR cycle enforcement |
| `coding-standards` | coder (via impl-protocol, for application source) | Stack-neutral core + stack packs: error handling, logging, functions, project-workflow conventions |
| `nitpick` | reviewer | Three-pass, 18-section review checklist, security scan, review rules, evidence-gated severity |
| `pr-review` | reviewer | End-to-end PR review (GitHub via `gh` by default; chains `nitpick`; uses an installed host skill for other hosts) |
| `task-schema` | dispatcher | YAML schemas for `tasks.yaml` (coordinator) and `subtask_NN.yaml` (write-once agent task) |
| `grill-with-docs` | conductor | Wrapper: loads `grilling` + `domain-modeling` (upstream: mattpocock/skills) |
| `grilling` | via `grill-with-docs` | Round-based design-tree interview; asks whole frontier per round, recommended answers |
| `domain-modeling` | via `grill-with-docs` | Challenges terms vs `GLOSSARY.md`, scenarios, code cross-check, inline glossary + sparing ADRs |
| `show-me` | conductor, architect (optional) | Visual explanations: pseudocode, call trees, Mermaid, diffs, HTML artifact in `.tmp/show-me/` (upstream: humanlayer/skills) |
| `herdr` | conductor (only on explicit request) | Control Herdr (terminal multiplexer / agent workspace CLI): panes, tabs, workspaces, other agents |
| `ast-grep` | scout, analyst, architect, coder, reviewer (optional) | Structural code search and rule writing with the `ast-grep` CLI (vendored, upstream: ast-grep/agent-skill) |
| `init-deep` | conductor | Generate hierarchical `AGENTS.md` files throughout a project tree |

---

## orchestration

**File:** `ai/skills/orchestration/SKILL.md`  
**Loaded by:** `conductor` (Tier 3 tasks; also for the PLAN route — NOT Tier 2 or other Tier 1 direct routes)

**Purpose:** Full pipeline enforcement rules. The conductor delegates to this skill for all multi-stage orchestration logic.

**Key content:**
- Mandatory pre-flight: `dev-workflow` check before any implementation
- Stage sequences (the routing tier table lives once in `conductor.md`)
- **Routing override prefixes** (`[[LIGHT]]`, `[[FULL]]`, `[[DIRECT:agent-name]]`) — user-driven tier bypass with acknowledgement rule
- Per-stage detailed instructions (DISCOVER through DELIVER)
- Scout dispatch prompt template (include verbatim) — in sibling `SCOUT-PROMPT-FORMAT.md`; scout findings structure in `DISCOVER-REPORT-FORMAT.md`
- PLAN research-loop dispatch prompt (questions list, `## Answers` report) — in sibling `RESEARCH-LOOP-PROMPT-FORMAT.md`
- Lazy-loaded siblings: `PR-PROVING-FORMAT.md` (conductor, only for a `#### PR proving request` block) and `DOCUMENTER-FORMAT.md` (read by the documenter per section: entry templates, report format)
- Stage skip conditions table
- Gate protocol (summarize → present → ask → wait)
- Gate bypass procedure
- **Checkpoint protocol** — write `.tmp/pipeline-state.yaml` after each stage; resume on session start; schema and write rules in sibling `PIPELINE-STATE-FORMAT.md`; resume and cleanup in `SKILL.md`
- Parallel dispatch rules (max 4 concurrent, all-or-nothing batch)
- Error recovery table (DONE / DONE_WITH_CONCERNS / NEEDS_CONTEXT / BLOCKED)
- Named single-agent routes (DISCOVER / RESEARCH / PLAN)
- Session state tracking with the todo tool

**When NOT to load:** Tier 2 and other Tier 1 direct routes (not PLAN) — `conductor.md` is sufficient for those.

---

## dev-workflow

**File:** `ai/skills/dev-workflow/SKILL.md`  
**Loaded by:** conductor (before any implementation task), scout, any implementer when working with branches/commits

**Purpose:** Generic development workflow conventions. Project conventions always win (CI, commit hooks, `CONTRIBUTING`, `AGENTS.md`); a same-ID skill replaces this one.

**Key content:**

**Before starting:**
1. Identify issue ID — only if the project uses an issue tracker (ask if unclear; omit if no ticket)
2. Determine task type (feature/bugfix; for backport/hotfix use a backport/release skill if one is installed)
3. Check if a branch already exists or needs to be created
4. Switch to the repo's base branch (`main`/`master`, or `dev` only if long-lived), pull latest, then create the task branch

**Branch naming:**
```
feature/<id>-short-description
bugfix/<id>-short-description
```
`<id>` = issue key if the project uses one, else omitted. Lowercase, hyphens only, 3–6 word description.

**Commit message format:** Conventional Commits
```
<type>(<optional scope>): <short description>

<optional body>
```
Valid types: `build|chore|ci|docs|feat|fix|perf|refactor|style|test`  
Rules: body only if the *why* needs explaining; ticket trailer (e.g. `refs: <ID>`) only if the project requires one — follow its format/position; `Co-authored-by:` after the body in the project's order.

**Before committing:** Run linter/formatter + unit tests in parallel; fix all violations; ask about integration tests and about starting the service.

**Before opening a PR:** Ask about rebase; check DB migrations, module/dependency wiring, tests, docs. Open as draft; mark ready once CI and the project's quality gates pass. No merge commits.

**Before merging:** Ask about rebase/squash; verify approval + resolved comments.

---

## impl-protocol

**File:** `ai/skills/impl-protocol/SKILL.md`  
**Loaded by:** `coder`, `infra` — before every subtask

**Purpose:** Shared 6-step execution protocol that every implementation agent follows. Defines steps 1, 2, 5, 6 (domain-specific steps 3 and 4 are defined in each agent's body).

**Key content:**

| Step | Description |
|------|-------------|
| 1 | Understand the task — read the given subtask file path (Tier 3) or inline text (Tier 2); do NOT search for other task files |
| 2 | Read the task's `read:` list to understand existing patterns and conventions (read the `plan_ref` section only if the goal is unclear) |
| 3 | (Domain-specific — e.g. write tests first for code agents, validate for infra) |
| 4 | (Domain-specific — implement) |
| 5 | Self-review: correctness, tests, style, no regressions — `coder`: coding-standards STOP gate; `infra`: Infra Checklist |
| 6 | Report status: `DONE` / `DONE_WITH_CONCERNS` / `NEEDS_CONTEXT` / `BLOCKED` |

**Infra variant of step 5:** Security (no hardcoded secrets), idempotency (can apply repeatedly), conventions (matches existing IaC patterns), validation (the `infra.md` command ran clean). Each item is `PASS`, `FIX APPLIED — what was wrong, what changed`, or `N/A — <reason>`.

**Status report format:**
```
## Status: DONE
### Changes Made
- `path/to/file` — [description]
### Tests
- All [N] tests passing
```

**Hard limits:** Do not modify files outside task scope; do not add undeclared dependencies; do not read task YAML files other than the subtask file path given in the prompt.

---

## tdd

**File:** `ai/skills/tdd/SKILL.md`  
**Loaded by:** `coder` — before every implementation task

**Purpose:** Enforces the RED-GREEN-REFACTOR cycle. No production code without a failing test first.

**Key content:**

**The Iron Law:** Write the failing test first. If production code was written before the test, delete it and start over.

**RED:** Write a test for the first acceptance criterion → run it → verify it fails for the right reason.  
**GREEN:** Write the minimum code to make it pass → run the test → run the full suite.  
**REFACTOR:** Clean up without changing behavior → run all tests.  
**REPEAT:** Move to the next acceptance criterion.

**What to test:** Happy path, edge cases (empty/null/zero/max), error cases, security cases.  
**What NOT to test:** Third-party library internals, language/framework behavior, trivial getters/setters.

**Rationalization table** (anti-rationalization patterns built in):
- "Too simple" → simple code has edge cases
- "I'll add tests later" → you won't
- "Works manually" → manual checks don't survive code changes

**Framework detection:** Detects vitest/jest/go test/pytest/JUnit/Cargo from project config files and runs appropriate commands.

---

## coding-standards

**Files:** `ai/skills/coding-standards/SKILL.md` (stack-neutral core) · `references/stack-{jvm,node,go,rust}.md` · `references/project-override.example.md`  
**Loaded by:** `coder` via `impl-protocol`, when a changed file is application source: the matching `references/stack-<id>.md` if `ai-stack --files <subtask files>` names a stack, core only if the source has no pack (python, bash, C#, …); not loaded by `infra` or for docs/config/IaC-only subtasks. `nitpick` shares only rule IDs with it, no files.

**Purpose:** Default conventions when the project has no established pattern. Project conventions always take precedence.

**Structure:** `SKILL.md` holds the override order, Phase 0 discovery (with the `ai-stack` router table), the core rules and the ⛔ STOP gate. Packs hold the stack rules R1, R2, R3, R6 and `<id>-cs-<n>`.

**Override order (highest first):** project `AGENTS.md`/`CLAUDE.md` → `CODING-STANDARDS.md` in the repo root (`<ID>: off`, `R7: <n>` max function lines, `R14: <n>` max line length, `P-CS…` additions; it beats a formatter config on the same limit; template `references/project-override.example.md`) → formatter/linter configs (the rule is then **BY TOOL**) → this skill.

**Core rules:** R4 errors (never swallow, typed, log at the boundary, fail fast) · R5 logging (project logger, levels, structured, no secrets/PII) · R7 functions (≤30 lines, ≤4 params, early returns; limits overridable) · R8 comments (why; `TODO(TICKET)`) · R12 workflow (project commit/branch/migration conventions, `dev-workflow`) · R13 discovery · R14 line length (formatter value, default 120) · R15 static analysis (run every linter that applies, zero violations).

**Pack rules:** R1 multi-line formatting, R2 naming, R3 field order, R6 imports per stack, plus `jvm-cs-1` log context (was R9), `jvm-cs-2` factories (was R10), `jvm-cs-3` overloads (was R11), `node-cs-1` named exports, `node-cs-2` no `console.log`.

**STOP gate:** one line per applicable ID (core + applied packs + `P-CS*`): `PASS` | `FIX APPLIED — <what>` | `OFF (project)` | `BY TOOL (<config>)` | `N/A — <reason>`; `impl-protocol` requires it in the coder report.

A same-ID `coding-standards` skill replaces this one; the project's `AGENTS.md` can add rules on top.

---

## nitpick

**File:** `ai/skills/nitpick/SKILL.md`  
**Loaded by:** `reviewer` (when no PR URL given; when PR URL given, `pr-review` chains this internally)

**Purpose:** Three stack-neutral passes (18 sections), a Stack pass, an optional security scan, review rules and evidence-gated severity. `SKILL.md` (≤175 lines / ≤10 KB) is a router; the passes and the stack pack live in `references/` (8 files; the skill dir holds ≤10 besides `SKILL.md`) and are read lazily, only when that pass starts. Every file is a markdown link with a when-to-read clause; one sentence resolves relative paths against the `SKILL.md` directory, with a project-first list-then-read fallback (no `${CLAUDE_SKILL_DIR}`). Safety rules (read-only, execution consent, untrusted PR/commit/comment text, no extra reviewers or subagents) sit at the top of `SKILL.md` so they survive Claude Code's compaction re-attach (first ~5k tokens).

**Key content:**

**Wording model:** the passes are the coverage stage (items read "Flag X when Y — severity, because Z"); PROVE, the one-sentence reporting threshold (`## What to report`) and the Pre-Report Gate are the filter stage. Review changed lines only (context may be read; breaking an untouched caller counts); skip what linters enforce; one finding per root cause; a clean review is valid.

**Pass 1 — Quick checks (§1–7)** (`references/pass-1-quick-checks.md`): scope vs stated intent, correctness (incl. undocumented behavior changes), tests (assertion strength, a regression test for fixes), security (trust boundaries only), quality, performance, conventions. Generated/vendored files are read only to line 10.

**Pass 2 — Deep analysis (§8–12)** (`references/pass-2-deep-analysis.md`):
- **8. Control flow & error contracts** — trace call sites and check the return/exception contract; swallowed exceptions, missing null guards, shared state, unawaited async, remote calls without timeout, wrapped errors that drop the cause. The tracing output feeds the hunt.
- **9. Architecture & layering** — layer bypasses, API objects in domain code, persistence ≠ business logic; enum/constant-set count assertion (T-2)
- **10. Naming** — ambiguous names, typos in public names are Important
- **11. Visibility & scope** — private-only methods, unused methods as Important
- **12. Configuration, compatibility & rollout** — migration story for renamed env vars, stale references after renames, API/wire compatibility, migration safety, dependency changes, feature-flag leaks, missing user-facing docs (R-37, Important)

**Pass 3 — Patterns (§13–17)** (`references/pass-3-patterns.md`):
- **13. Transaction safety** — related writes without an atomic boundary = Important
- **14. DRY** — extract shared logic and constants, no mutable accumulator params
- **15. Defensive coding** — validation at trust boundaries, boundary checks
- **16. Observability** — log injection, log level fits the event
- **17. Follow-up scope** — out-of-scope pre-existing issues and TODOs without a ticket = Suggestion (T-3)

**Stack pass** (`references/stack-jvm.md`): stack packs hold stack-specific checks so other stacks don't load them. A pack applies per changed file when that file is a source or build file of the stack **and** a build file of that stack exists in its directory or a parent (monorepos work; a stray `.java` without a build file loads nothing). The Scope line carries `stack: <id> (<build file>)` or `stack: none`; the scope item `stack` runs the pass alone (verdict at most COMMENT).
- **`stack-jvm.md`** (jvm-1…9, detection by `pom.xml`/`build.gradle(.kts)`/`settings.gradle(.kts)`; Bazel, Ant and sbt are not detected): checked-exception contracts, module exports vs interfaces, `*Dto|*Data|*Response` suffix taste, test utilities in `src/main`, several `dao.*`/`repository.*` writes without `@Transactional` (refines §13), `Objects.equals`, static factories, MDC identifiers.
- **`jvm-9` — JVM file size (user decision):** every *changed* `.java`/`.kt`/`.kts`/`.groovy` file (classes and tests) whose total length after the change is over 300 lines gets a Suggestion, over 600 lines Important (never Critical), cited as `file:1` + line count. It is file-level (the named exception to changed-lines-only), counts total lines after the change (not the diff), and applies only when the jvm pack is loaded: Python, TS, Markdown and every non-JVM file are out of scope. Exempt: generated sources (marker in the first 10 lines, `generated/`, `gen/`, `build/`, `target/`, `linguist-generated`), vendored paths and Gradle build scripts (`*.gradle`, `*.gradle.kts`; the exemption is `jvm-9` only, `.kts` stays in detection and in jvm-1…8). The repeat Suggestion on old long files and the COMMENT verdict above 600 lines are accepted by the user; do not "fix the noise" and do not move the rule into the neutral passes. Passes 1–3 contain no file-size rule.
- **New packs** follow `references/stack-<id>.md`, rule IDs `<id>-<n>` (stable, never renumbered), one router row, ≤55 lines / ≤3.2 KB, a fire scenario plus a decoy repo of another stack (`ai/AGENTS.md`).

**Pass 4 — Review rules (§18):** reads global `~/.config/ai/review-rules.md` (IDs `G…`, lives outside this repo and is symlinked manually, single slot) and then the project-root `REVIEW.md` (IDs `P…`; in PR reviews from the base branch via `git show <base>:REVIEW.md`). The later source wins. Rules may add checks and recalibrate severity but not disable evidence gating or read-only rules; findings cite the rule ID. No rules → skipped with one line. Authoring template: `references/review-rules.example.md` (never read during reviews).

**Scope:** passed as plain text (`Nitpick scope: …`), default `standard` (Passes 1–3 + Stack pass + Pass 4 + PROVE). Items: `standard | pass-1 | pass-2 | pass-3 | stack | pass-4 | §N | security | prove`. `§N` reads only that section. Output always has `Scope: ran …; skipped …; stack: <id> (<build file>) | none; n/a: <item — reason>` (`n/a:` only when nothing in the change can trigger the item).
- **Verdicts:** APPROVED requires `standard` (alone or with `security`). The security-mode scope `§4, security, pass-4, prove` reports `Security: PASS|FAIL` only. Any other partial scope: at most COMMENT; CHANGES_REQUESTED needs a PROVEN Critical.
- Reviewer mode → scope: `review` → `standard`; `security` → `§4, security, pass-4, prove`; `full` → `standard, security`.

**Security scan** (`references/security-scan.md`, scope item `security`): S1 secrets, S2 injection, S3 auth, S4 data exposure, S5 dependencies, S6 infrastructure; adds the `Security: PASS|FAIL` line (FAIL = ≥1 PROVEN Critical security finding; PASS with unproven Critical candidates reads `PASS (n unverified Critical candidates)`).

**PROVE** (`references/prove-core.md` always; `references/prove-exec.md` only with a Critical candidate):
- **Hunt** — only if `pass-2` ran; ≤10 failure-mode hypotheses from Pass 2's call tracing, each ending as a finding, refuted by quoted code, or dropped. Never padded.
- **Gating** — only PROVEN findings (incl. `PROVEN (static)`) may be Critical; UNPROVEN ≤ Important under "Needs human review"; REFUTED dropped (one line each). Repros run only for Critical candidates (≤5, ~60 s each) in `.tmp/review-proof/<NN>-<slug>/`, only if the caller permits execution; otherwise UNPROVEN with a proposed repro. Important behavioral findings get a written failure scenario, no execution.
- **Cleanup & promotion** — REFUTED/UNPROVEN repros removed, PROVEN kept; the report may propose `T1…` promotions to permanent tests (an implementer acts after user approval, never the reviewer).
- `.tmp/` is gitignored in this repo; PROVE warns in projects that don't ignore it and never edits `.gitignore`.

**Severity classification:**
| Level | Meaning |
|-------|---------|
| Critical | Blocks merge — incorrect behavior, data loss, security, missing core requirement |
| Important | Should fix — logic issues, missing edge cases, pattern violations, incomplete tests, missing user-facing docs (env var, config key, event, CLI command, public API — R-37, defined in the skill; `reviewer.md` no longer overrides it) |
| Suggestion | Nice to have — style, minor optimizations, documentation improvements beyond §12's user-facing docs |

**Anti-patterns in reviews:** Avoid rubber-stamping, severity inflation (style as Important/Critical), scope creep or blocking on preference, no-context criticism, and unproven severity or padding; each anti-pattern names its alternative.

---

## pr-review

**File:** `ai/skills/pr-review/SKILL.md`  
**Loaded by:** `reviewer` (when a PR URL is given); `conductor` (loads for reviewer dispatch)

**Purpose:** Full end-to-end PR review workflow. GitHub (`gh`) by default; other hosts need an installed host skill. Fetches PR data (read-only), runs full `nitpick` checklist, and reports findings to the user. Never posts comments or approves.

**Key content:**

**Step 0 — Verify tooling and context:** GitHub by default; for another host, load its installed host skill before using that host's CLI (if none installed, ask the user how to proceed). Check `gh auth status`; fetch and echo PR title/branch via `gh pr view --json`; stop on 404/missing title.

**Step 1 — Fetch PR data (read-only):** `gh pr view --json …,files,comments`, `gh pr diff`, `gh pr checks`; read checked-out source files (max 40, production code first). For other hosts use the host skill's read-only commands; if existing comments can't be fetched, say so in the report.

**Step 2 — Check for project-specific rules:** Review rules are discovered by `nitpick` Pass 4 (`REVIEW.md` read from the base branch); if found, show `[Project rules active]`.

**Step 3 — Run nitpick checklist:** Load `nitpick` skill; apply the three-pass, 18-section checklist and pass through any `Nitpick scope:` line (default `standard`). Never execute PR code without explicit user consent; until then behavioral findings stay UNPROVEN with proposed repros.

**Step 3b — PR proving mode (opt-in):** only when Critical behavioral candidates could not be proven statically.
1. Ask verbatim: "Download the PR code into `.tmp/` to prove findings by running repros? (a snapshot is NOT a sandbox: repros run with your user's permissions, home dir and network)". On decline: nothing is downloaded, findings stay UNPROVEN.
2. Who asks: `pr-review` if it can ask the user and run the download itself; otherwise (e.g. inside the reviewer agent, which never asks and cannot download) the report ends with a `#### PR proving request` block (PR number, head SHA, candidates, download commands) and the calling session asks and downloads.
3. Download, one command at a time: `gh pr view --json number,headRefOid`, `git check-ignore .tmp/review-pr-<N>/` (empty → warn), `mkdir -p`, `git fetch --no-tags <repo> pull/<N>/head`, `git rev-parse FETCH_HEAD` (must equal `headRefOid`, else abort "PR changed during review"), `git archive FETCH_HEAD | tar -x -C .tmp/review-pr-<N>`. Plain snapshot: no `.git`, no worktree, no dependency install (repros needing deps stay UNPROVEN). Needs a local clone of the project; other hosts only via an installed host skill.
4. Phase 2: `reviewer` gets `snapshot:`, `head_sha`, the candidates and `Nitpick scope: prove (original scope: …)`; it reads code from the snapshot, reports symlinks (`find … -type l`) and writes repros to the main `.tmp/review-proof/pr-<N>-<NN>-<slug>/`. The report gets a PROVE addendum with the recomputed verdict.
5. Cleanup: ask "Delete `.tmp/review-pr-<N>/`?" and run `rm -rf` only after the user confirms.

**Step 4 — Compile report:** Output: platform, branch, `[Project rules active]` if applicable, summary, findings (structure defined by `nitpick` "Final Review Output Structure", not repeated here), verdict (APPROVED / CHANGES_REQUESTED / COMMENT).

**Step 5 — Hand over findings:** Present the report to the user. The skill is read-only; nothing is posted to the PR.

**Review principles:** Read every file; stop on fetch failures (never fabricate); Important/Critical for real problems only; scope pre-existing code to Suggestion; always explain why.

---

## task-schema

**File:** `ai/skills/task-schema/SKILL.md`  
**Loaded by:** `dispatcher` — always, before creating any task files

**Purpose:** Defines the YAML schema for `tasks.yaml` (mutable coordinator, conductor-owned) and `subtask_NN.yaml` (write-once, agent-read-only) files in `.tmp/tasks/{feature}/`.

**Key content:**

**Separation of concerns:**
- `tasks.yaml` — lean coordinator; only the conductor writes to it; holds feature metadata, batch order, agent assignments, and mutable status. Updated after each subtask completes.
- `subtask_NN.yaml` — write-once; dispatcher writes it, the implementer reads it itself by path; contains everything an agent needs to execute; **no status field**.

**`tasks.yaml` fields:** `feature`, `plan_ref`, `created`, `batches[]` (`batch` number, `tasks[]` with `id`, `agent`, `depends_on[]`, `status` = pending/in_progress/completed/blocked/needs_context).

**`subtask_NN.yaml` fields:** `agent`, `files[]`, `read[]` (optional), `goal`, `criteria[]`, `plan_ref` (optional, quoted `"<plan>#<step heading>"`). No `status`; extra context is folded into `goal`. Sizing: cohesion first, soft upper bound ~8 files / one module or layer / ~6 criteria.

**Status transitions (in `tasks.yaml` only):** `pending → in_progress → completed | blocked | needs_context`

**Agent assignment rules:**
| Domain | Agent |
|--------|-------|
| `Dockerfile`, K8s `.yaml`, `.tf`, Helm, CI | `infra` |
| Everything else (frontend, backend, scripts, docs, config, mixed, unclear) | `coder` |

**Batch rules:** Max 4 tasks per batch (conductor limit); tasks with shared `files_to_modify` must be in different batches; all tasks in the same batch have `parallel: true`.

---

## grill-with-docs

**Files:** `ai/skills/grill-with-docs/SKILL.md` (wrapper)  
**Loaded by:** `conductor` — when the user picks `[g] Grill it` in the post-plan menu, or asks to grill/stress-test/challenge a plan  
**Source:** [mattpocock/skills](https://github.com/mattpocock/skills)

**Purpose:** Loads `grilling` and `domain-modeling` and follows both.

## grilling

**File:** `ai/skills/grilling/SKILL.md`  
**Purpose:** Interview as a design tree. Each round asks the full frontier (all questions whose prerequisites are settled), numbered, each with a recommended answer worded so "yes" accepts it. Facts are looked up by a fresh-context subagent, not asked of the user. Done when the frontier is empty and the user confirms; do not act before that.

## domain-modeling

**Files:** `ai/skills/domain-modeling/SKILL.md` · `GLOSSARY-FORMAT.md` · `ADR-FORMAT.md`  
**Purpose:** Challenge terms against `GLOSSARY.md` (`GLOSSARY-MAP.md` for multi-context repos), sharpen fuzzy language, stress-test with scenarios, cross-reference code, update the glossary inline (no implementation details), offer an ADR only if hard to reverse + surprising + real trade-off (`docs/adr/NNNN-slug.md`).

## show-me

**File:** `ai/skills/show-me/SKILL.md`  
**Loaded by:** `conductor` (direct route "show me / visualize"), `architect` (optional)  
**Source:** [humanlayer/skills](https://github.com/humanlayer/skills/tree/main/plugins/show-me)  
**Purpose:** Smallest sufficient visual: pseudocode, call tree, component/file tree, Mermaid, diff, or one HTML artifact written to `.tmp/show-me/` and opened with `open`/`xdg-open`. `conductor` and `architect` may write only that folder (plus `architect`'s `.tmp/plan/`).

---

## herdr

**File:** `ai/skills/herdr/SKILL.md`  
**Loaded by:** any agent, **only** when the user explicitly mentions Herdr

**Purpose:** Control Herdr, a terminal multiplexer for coding agents, through the `herdr` CLI — inspect/create workspaces, tabs and panes, run commands, read output, and drive other agents. Requires `HERDR_ENV=1` (must be running inside a Herdr-managed pane); never used merely because a task could benefit from a background terminal or parallelism.

---

## ast-grep

**File:** `ai/skills/ast-grep/SKILL.md` (+ `references/rule_reference.md`)  
**Loaded by:** scout, analyst, architect, coder, reviewer (contextual, when writing ast-grep rules)  
**Triggers:** structural code search/refactor, AST pattern queries beyond text search

**Purpose:** Guide for translating natural-language queries into ast-grep rules and running them with the `ast-grep` binary (never `sg`). Vendored from https://github.com/ast-grep/agent-skill (MIT).

---

## init-deep

**File:** `ai/skills/init-deep/SKILL.md`  
**Loaded by:** conductor (when user runs `/init-deep` or asks to generate AGENTS.md files)

**Purpose:** Generates a hierarchy of `AGENTS.md` files throughout a project tree. Root first, then scored subdirectories written in parallel.

**Usage:**
```
/init-deep                   # Update mode: add/update where warranted
/init-deep --create-new      # Remove all existing → regenerate from scratch
/init-deep --max-depth=2     # Limit depth (default: 3)
```

**Workflow phases:**

**Phase 1 — Discovery (parallel):**
- Shell structural analysis: directory depth, file density, code file concentration, existing AGENTS.md locations
- Read all existing AGENTS.md files (preserve hand-written gotchas)
- Dispatch scout subagents (2–8, scaled by project size) for architecture, conventions, test patterns, anti-patterns

**Phase 2 — Scoring:** Score each candidate directory on: file count (3×), subdir count (2×), code ratio (2×), module boundary (2×), unique conventions (2×), own config file (1×). Create if score > 15; create if distinct domain and 8–15; skip if < 8.

**Phase 2b — agent_docs generation** *(when rich documentation sources exist):*
- Scan for README.md files, large `.md` files, `/docs` directories
- Apply the "would removing this cause agent mistakes?" test
- Create `agent_docs/` at project root for deep topics that are too large for AGENTS.md
- Write topic files (e.g. `pipeline.md`, `agent-catalog.md`, `skill-catalog.md`)
- Add `## DEEP DIVES` section to root AGENTS.md linking to these files

**Phase 3 — Generation:**
- Root `AGENTS.md`: 50–150 lines; sections: OVERVIEW, STRUCTURE, WHERE TO LOOK, CONVENTIONS, ANTI-PATTERNS, BUILD & TEST, NOTES, DEEP DIVES (if agent_docs exist)
- Subdirectory AGENTS.md: dispatch coder agents in parallel (max 4); 30–80 lines; never repeat parent content

**Phase 4 — Review & deduplicate:** Check for generic content, duplication, line limits, telegraphic style. Delete subdirectory files that mostly duplicate the parent.

**Anti-patterns:** Over-documenting (not every dir needs one), generic content, redundancy with parent, verbose style, sequential writes.

---

## Agent × Skill Loading Matrix

| Skill | conductor | scout | analyst | architect | dispatcher | coder | infra | documenter | reviewer | deployer |
|-------|:---------:|:-----:|:-------:|:---------:|:----------:|:-----:|:-----:|:----------:|:--------:|:--------:|
| `orchestration` | ● | | | | | | | | | |
| `dev-workflow` | ● | ○ | | | | | | | | ○ |
| `impl-protocol` | | | | | | ● | ● | | | |
| `tdd` | | | | | | ● | | | | |
| `coding-standards` | | | | | | ● | | | | |
| `nitpick` | | | | | | | | | ● | |
| `pr-review` | ○ | | | | | | | | ● | |
| `task-schema` | | | | | ● | | | | | |
| `init-deep` | ● | | | | | | | | | |
| `grill-with-docs` | ○ | | | | | | | | | |
| `herdr` | ○ | | | | | | | | | |
| `ast-grep` | | ○ | ○ | ○ | | ○ | | | ○ | |
| PR-host skill (if installed) | ○ | | | | | | | | ○ | |
| Code-host CI skill (if installed) | | | | | | | ○ | | | ○ |
| Issue-tracker / wiki skill (if installed) | ○ | | | | | | | | | |
| Internal knowledge-base skill (if installed) | ○ | | ○ | | | | | | | |
| Backport/release skill (if installed) | ○ | | | | | | | | | |

**Legend:** ● = always loaded | ○ = loaded when relevant (contextual)

> Note: the last five rows are optional integration skills by role — not part of this repo (no directory under `ai/skills/`). `herdr` is loaded only on explicit user request.
