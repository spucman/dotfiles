# AI Agent System

This directory contains the configuration for a multi-agent AI system built on top of [OpenCode](https://opencode.ai) 2.x. It is composed of **agents** (specialist AI personas with scoped permissions) and **skills** (reusable instruction modules loaded on demand).

---

## How It Works

The system uses a **Conductor–Subagent** architecture:

- The **Conductor** is the primary agent. It understands your intent, routes work to the right specialists, and gates every pipeline stage for your approval. OpenCode starts it by default; in Claude Code start it with `claude --agent conductor`.
- **Subagents** are dispatched by the Conductor for specific jobs (research, planning, coding, documentation, review, etc.) and are given exactly the context they need — nothing more.
- **Skills** are focused instruction documents that agents load dynamically when a task matches their domain. They encode workflows, conventions, and tool knowledge without bloating every agent's baseline context.

---

## Directory Structure

```
ai/
├── agents/           # Agent definitions (.md, native OpenCode V2 frontmatter: description, mode, model, permissions)
│   ├── conductor.md
│   ├── scout.md
│   ├── analyst.md
│   ├── architect.md
│   ├── dispatcher.md
│   ├── coder.md
│   ├── infra.md
│   ├── documenter.md
│   ├── reviewer.md
│   └── deployer.md
├── skills/           # Generic skills (integration skills for a specific host/tracker/knowledge base are installed separately)
│   ├── nitpick/      # SKILL.md router + references/: pass-1-quick-checks, pass-2-deep-analysis, pass-3-patterns, stack-jvm, prove-core, prove-exec, security-scan, review-rules.example
│   ├── coding-standards/  # SKILL.md (stack-neutral core) + references/: stack-{jvm,node,go,rust}, project-override.example
│   ├── orchestration/     # SKILL.md + *-FORMAT.md (SCOUT-PROMPT, DISCOVER-REPORT, RESEARCH-LOOP-PROMPT, PIPELINE-STATE; lazy: PR-PROVING, DOCUMENTER)
│   ├── ast-grep/
│   ├── dev-workflow/
│   ├── domain-modeling/
│   ├── grill-with-docs/
│   ├── grilling/
│   ├── herdr/
│   ├── impl-protocol/
│   ├── init-deep/
│   ├── pr-review/
│   ├── show-me/
│   ├── task-schema/
│   └── tdd/
├── rules/            # Plain .md, active every session (loaded via `instructions` in opencode.jsonc)
│   └── global.md
├── bin/              # ai-* helper commands (ai-stack, ai-changes, ai-review-check, ai-pipeline, ai-fingerprint, ai-commit-check, ai-doctor) → ~/.local/bin
├── lib/              # installer helpers, gen-claude-agents, lint-ai.py, review-format.sh, upstream-skills.txt
├── tests/            # self-tests (bin/, lib/<area>/, hooks/, lib.sh); root tests/scripts/ covers scripts/
├── evals/            # Eval corpora outside skill dirs
│   ├── nitpick/      # scenarios/, make-fixture.sh, run-matrix.sh, run-gate.sh, score-mechanical.sh, static-checks.sh, test-static.sh, lib-validity.sh
│   └── pr-review/    # evals.json
├── check.sh          # runs all repo checks
├── GETTING-STARTED.md    # Using the setup: install, verify, extend locally
├── CONTRIBUTION.md       # Changing the repo: skills, agents, helpers, tests, checks, budgets
└── install-opencode.sh   # Links agents/ skills/ rules/ + ../config/opencode/{opencode.jsonc,cli.json} → ~/.config/opencode/; prunes dangling links

config/opencode/
├── opencode.jsonc    # default model/agent, global permissions, file protection
└── cli.json          # terminal client settings (theme, diffs)

config/claude/        # Claude Code config kept in the repo (not linked by install-opencode.sh)
├── CLAUDE.md         # global rules + LSP notes
├── settings.json     # env, permissions
├── hooks/            # file-protection.sh, agent-write-guard.sh
└── themes/           # rosepine.json
```

---

## Agents

### 🎼 Conductor — Master Orchestrator
**File:** `agents/conductor.md` | **Mode:** Primary | **Model:** Sonnet 5.5 (`medium`)

The Conductor is the entry point for every interaction. It never writes code itself — its sole job is to understand intent, coordinate the right specialists, and enforce quality gates.

---

#### Intent Detection — Direct Route vs. Full Pipeline

On every request the Conductor first classifies intent. Simple, well-scoped tasks are **directly routed** to the right agent without spinning up the full 7-stage pipeline. The routing table (Tier 1 direct routes) and the tier triggers live once in [`agents/conductor.md`](agents/conductor.md#intent-detection--routing).

A **Light Pipeline** (Tier 2) handles focused changes: 2–4 files within the same module, no design decisions needed, no new user-facing surface. The implementer runs linters and tests itself; there are no approval gates, and no `documenter`, `reviewer` or `deployer` by default.

```mermaid
flowchart LR
    S["scout / analyst<br/>only if needed"] -.-> E["coder / infra"]
    E --> DONE["Report result<br/>+ verification"]
    DONE -. "security-sensitive change,<br/>offered" .-> SEC["reviewer (security)"]
    DONE -. "new user-facing surface,<br/>offered" .-> DOC["documenter"]
```

Single-file and DevOps implementation routes (Tier 1) end the same way.

The **full 7-stage pipeline** is triggered when 5+ files are affected, requires design decisions, has cross-cutting concerns, introduces new user-facing surface, or the user explicitly asks for it.

```mermaid
flowchart TD
    U["User request"] --> CP{"pipeline-state.yaml<br/>exists?"}
    CP -- yes --> RES["Offer to resume"]
    CP -- no --> OV{"Override prefix?"}
    OV -- "[[DIRECT:agent]]" --> DIRECT["Dispatch named agent"]
    OV -- "[[LIGHT]]" --> T2
    OV -- "[[FULL]]" --> T3
    OV -- none --> CL{"Classify intent"}
    CL -- "single route<br/>(review, research, docs, ...)" --> T1["Tier 1: direct route"]
    CL -- "2-4 files, same module,<br/>no new surface" --> T2["Tier 2: Light pipeline<br/>implementer only"]
    CL -- "5+ files, design decisions,<br/>new surface" --> T3["Tier 3: Full pipeline"]
```

**Routing override prefixes** (`[[LIGHT]]` = Tier 2, `[[FULL]]` = Tier 3, `[[DIRECT:agent-name]]` = named agent, no pipeline) let users bypass automatic classification; the table is in [`agents/conductor.md`](agents/conductor.md#routing-override-prefixes).

The Conductor acknowledges the override before routing: *"Routing override detected: [[FULL]] — running full pipeline."*

---

#### Full Pipeline

```mermaid
flowchart LR
    D1["1 DISCOVER<br/>scout + analyst"] --> D2["2 PLAN<br/>architect"]
    D2 --> D3["3 DIVIDE<br/>dispatcher"]
    D3 --> D4["4 EXECUTE<br/>coder / infra"]
    D4 --> D5["5 DOCUMENT<br/>documenter"]
    D5 --> D6["6 REVIEW<br/>reviewer (full)"]
    D6 --> D7["7 DELIVER<br/>deployer"]
    D6 -. "Critical finding" .-> D4
    D5 -. "gap" .-> D4
    D4 -. "BLOCKED / NEEDS_CONTEXT" .-> D4
    D2 -. "NEEDS_CONTEXT (research loop)" .-> D1
    D1 -. "new reports → re-dispatch architect" .-> D2
```

Every arrow between stages passes through an approval gate: the Conductor summarises, asks, and waits. The dotted PLAN ↔ DISCOVER loop is the exception: when the architect lacks a decisive fact it returns `NEEDS_CONTEXT`, and the Conductor runs targeted scout/analyst research and re-dispatches it without a gate (max 2 rounds). Details: [`agent_docs/pipeline.md`](../agent_docs/pipeline.md#plan-research-loop).

| Stage | Agent(s) dispatched | Output |
|-------|-------------------|--------|
| **DISCOVER** | `scout` + `analyst` (parallel) | Context report (codebase + external research) |
| **PLAN** | `architect` | Plan document written to `.tmp/plan/YYYY-MM-DD-feature.md` |
| **DIVIDE** | `dispatcher` | YAML task files in `.tmp/tasks/{feature}/` |
| **EXECUTE** | `coder` / `infra` (parallel batches) | Code changes |
| **DOCUMENT** | `documenter` | Always dispatched; self-detects and updates docs for new env vars, config keys, events, CLI flags (or reports "No Documentation Needed") |
| **REVIEW** | `reviewer` (mode: full) | Combined review + security scan report |
| **DELIVER** | `deployer` | Build + test verification |

**Approval gates:** The Conductor pauses after every stage, summarises findings, and explicitly asks for confirmation before proceeding. The user can approve, request changes, or ask to skip a gate (the Conductor confirms the consequences before bypassing).

**Checkpoint protocol:** After each gate closes the Conductor writes `.tmp/pipeline-state.yaml` recording the last completed stage, artifact paths (`reports: []` for scout/analyst reports, plan, tasks dir), `branch` and `base_commit` (the reviewer diffs from it). Task status lives in `tasks.yaml`, not in the state file. On session start, if this file exists, the Conductor offers to resume from where the previous session left off. The file is deleted after DELIVER completes; DELIVER also offers to delete this feature's `.tmp/{reports,plan,tasks}` files.

---

#### Dispatch Protocol — How the Conductor Delegates

Every subagent is dispatched via the `subagent` tool with a **self-contained prompt** — subagents have zero session context, so the Conductor provides everything inline:

1. **What to do** — full subtask description and acceptance criteria
2. **Where to look** — relevant file paths and context from the research phase
3. **What to follow** — reference to the plan section and existing patterns
4. **Which skills to load** — e.g. `"Load the tdd and impl-protocol skills before starting."`
5. **What to return** — expected status format (`DONE` / `DONE_WITH_CONCERNS` / `NEEDS_CONTEXT` / `BLOCKED`) plus a change summary

In Tier 3 the Conductor passes the subtask file path (`.tmp/tasks/{feature}/subtask_NN.yaml`) and the implementer reads that one file itself (never other task files); in Tier 2 the subtask is given inline. If a task or plan contradicts the current source, the implementer returns `BLOCKED` with `path:line` evidence.

---

#### Parallel Execution Rules

The Conductor dispatches up to **4 agents simultaneously** when tasks are independent:

- Tasks with `parallel: true` and no unresolved `depends_on` run in the same batch
- Multiple `subagent` calls are issued in a single message to run in parallel — subagents always run in the background and report back when idle; the Conductor never polls or sleeps
- Tasks sharing the same `files_to_modify` are **never** put in the same parallel batch
- The Conductor waits for **all** agents in a batch to complete before starting the next batch
- If any agent in a batch returns `BLOCKED`, the entire batch is paused and the user is consulted

---

#### Failure Handling

| Agent status | Conductor action |
|-------------|-----------------|
| `DONE` | Mark complete, proceed |
| `DONE_WITH_CONCERNS` | Present concerns to user, ask whether to proceed or address |
| `NEEDS_CONTEXT` | Provide the missing context, re-dispatch the same agent. From `architect`: research loop, see [PLAN Research Loop](../agent_docs/pipeline.md#plan-research-loop) |
| `BLOCKED` | Stop pipeline, surface the blocker, ask for guidance |
| Critical review finding | Present to user, ask whether to fix or override; if fix → re-dispatch implementer → re-review |
| Critical security finding | Present to user, ask whether to fix or accept risk; if fix → re-dispatch implementer |

---

#### Post-Plan Flow

After the `architect` produces a plan document the Conductor always asks what to do next:

> "A plan has been created at `.tmp/plan/…`. What would you like to do next?
> - **[g] Grill it** — stress-test the plan against the codebase domain model and glossary
> - **[i] Implement** — proceed to DIVIDE and implementation
> - **[skip]** — continue without any of the above"

```mermaid
flowchart TD
    A["architect finishes<br/>plan at .tmp/plan/..."] --> Q{"Conductor asks user"}
    Q -- "[g] Grill" --> G["load grill-with-docs<br/>run session inline"]
    G --> Q
    Q -- "[i] Implement" --> N["continue pipeline<br/>DIVIDE -> EXECUTE -> ..."]
    Q -- "[skip]" --> N
```

On `[g]` the Conductor loads `grill-with-docs` and runs the session inline (updating `GLOSSARY.md` / ADRs as decisions crystallise). After the session it re-presents the same options.

---

#### What the Conductor Never Does

- **Never writes or edits code** — it delegates to implementers
- **Never skips Tier 3 approval gates** — even if the user says "just do it" (confirms consequences first)
- **Never dispatches more than 4 agents in parallel**
- **Never assumes subagents have context** — everything is provided inline
- **Never merges, pushes, or deploys** without explicit user approval

---

### 🔍 Scout — Internal Research Agent
**File:** `agents/scout.md` | **Mode:** Subagent | **Model:** Haiku 5.5 (`high`) | **Read-only** (writes `.tmp/reports/` only)

Explores the local codebase to give downstream agents (architect, implementers, reviewers) everything they need to work effectively.

**What it does:**
- Detects language, framework, build system, and project structure
- Maps architecture patterns, entry points, and module boundaries
- Finds files directly related to the requested change and their impact radius
- Discovers naming conventions, error handling patterns, testing patterns
- Reads CI/CD configs, Docker files, and deployment manifests

**Incremental:** `AGENTS.md` / `agent_docs` are the baseline — Scout doesn't restate them, investigates only the gaps for the request, and lists contradicted `AGENTS.md` statements under "agent_docs candidates". Uses `path:line` refs; excerpts only for non-obvious snippets.

**Output:** One report format (`DISCOVER-REPORT-FORMAT.md`) with scope, a files table (path, role, why relevant), non-obvious excerpts, conventions, risks/unknowns, and "agent_docs candidates".

**Skills it loads:** `dev-workflow`

---

### 📚 Analyst — External Research Agent
**File:** `agents/analyst.md` | **Mode:** Subagent | **Model:** Sonnet 5.5 (`medium`) | **Read-only** (writes `.tmp/reports/` only)

Gathers everything the Scout can't: third-party documentation, best practices, and internal knowledge-base content when an integration is installed.

**What it does:**
- Fetches official docs for libraries and frameworks in use
- Looks up migration guides, breaking changes, deprecation notices
- Researches security and performance best practices for the tech stack
- Queries an installed internal knowledge-base skill/MCP (if any) for component docs, API contracts, team ownership, and templates

**Output:** A structured `## External Research Report` with documentation findings, best practices, internal context, and source links.

**Skills it loads:** an internal knowledge-base skill, if one is installed

---

### 🏛️ Architect — Planning Agent
**File:** `agents/architect.md` | **Mode:** Subagent | **Model:** Opus 5.5 (`medium`) | writes `.tmp/plan/` only

Transforms research context into detailed, actionable implementation plans.

**What it does:**
- Proposes 2–3 approach options with pros, cons, risk level, and effort estimates
- Writes the approved plan to `.tmp/plan/{date}-{feature}.md`
- Plan includes: scope, architecture decisions, affected files table, step-by-step implementation, test strategy, risk assessment, rollback plan
- Every step names exact file paths — detailed enough for an agent with zero project knowledge to execute
- Verifies facts itself with a read-only shell allowlist (scout's minus `sort`, `uniq`, `file`, `git branch`, `git show`, unrestricted `git diff`; a prefix-pattern mitigation against accidental writes, not a hard boundary — e.g. `git log --output=<file>` can still write); if a decisive fact is missing it returns `NEEDS_CONTEXT` with numbered questions tagged `scout` / `analyst` instead of guessing

**Skills it loads:** Project-specific as needed

---

### 📋 Dispatcher — Task Division Agent
**File:** `agents/dispatcher.md` | **Mode:** Subagent | **Model:** Haiku 5.5 (`high`) | writes `.tmp/tasks/` only

Breaks an approved plan into cohesive YAML task files that implementation agents can execute independently.

**What it does:**
- Creates `.tmp/tasks/{feature}/tasks.yaml` (coordinator: feature metadata, batch dependency graph, mutable status — conductor-owned)
- Creates `.tmp/tasks/{feature}/subtask_NN.yaml` for each cohesive unit of work (write-once, no status field)
- Assigns the right `agent` (`infra` for IaC/CI files, `coder` for everything else) based on file types
- Sizes tasks by cohesion (a module/file set), not by minutes; merges tasks that read mostly the same files and doesn't split just for parallelism (each task costs ~10k tokens of skill loading); soft upper bound: split above ~8 files, more than one module/layer, or ~6 criteria
- Groups tasks into parallel batches, respecting dependencies and the 4-agent-per-batch limit
- Each subtask includes: `agent`, `files`, self-contained `goal`, `criteria`, plus optional `read:` list and a quoted `plan_ref: "<plan>#<step heading>"` (read only if the goal is unclear)

**Skills it loads:** `task-schema`

---

### 🏗️ Infra — Infrastructure Implementation Agent
**File:** `agents/infra.md` | **Mode:** Subagent | **Model:** Sonnet 5.5 (`medium`)

Writes infrastructure-as-code and CI/CD configurations.

**Specialties:** Docker (multi-stage, distroless), Kubernetes (Deployments, Services, RBAC, CRDs), Helm, Terraform, GitHub Actions, AWS/GCP/Azure, Prometheus/Grafana and other observability platforms, Vault/SOPS

**Validation:** Runs `helm lint`, `terraform validate`, `docker build --check`, `kubectl --dry-run` before reporting

**Hard rules:** No hardcoded secrets, no `latest` image tags, no missing resource limits, no overly permissive RBAC

**Skills it loads:** `impl-protocol` (plus the code host's CI/CD skill, if installed). Does **not** load `coding-standards` (it is IaC, not application source); reports an Infra Checklist instead — Security, Idempotency, Conventions, Validation, each PASS/FIX.

---

### 🛠️ Coder — General Implementation Agent
**File:** `agents/coder.md` | **Mode:** Subagent | **Model:** Sonnet 5.5 (`medium`)

The single general-purpose implementer for all application code — frontend, backend, scripts, config, docs — and overflow capacity in parallel batches. Replaces the former `frontend` and `backend` agents; only IaC/CI work goes to `infra`.

**Handles:** Any language (TS, JS, Python, Go, Java, Rust, C#, Ruby), UI and server-side code, configuration files (JSON/YAML/TOML), build scripts, documentation, database migrations, or any other file type.

**Protocol:** Read context → TDD first (unless task is documentation/config) → implement minimum code → self-review → report status.

**Skills it loads:** `impl-protocol`, `tdd` (`impl-protocol` loads `coding-standards` for application source)

---

### 📄 Documenter — Documentation Agent
**File:** `agents/documenter.md` | **Mode:** Subagent | **Model:** Haiku 5.5 (`high`)

Ensures that new user-facing surface introduced by code changes is properly documented. In Tier 3 it runs after implementation (EXECUTE) and before code review, so reviewers see the full picture including docs; after Tier 2 or a direct implementation it is only offered, when new surface is reported.

**What it detects:**
- New environment variables (any language)
- New configuration keys (YAML, TOML, JSON schemas, typed config files)
- New events and message types (Kafka topics, event bus, WebSocket)
- New CLI flags and arguments
- New feature flags
- New exported public interfaces (library code)
- New secret references (documents the key name and purpose — never the value)
- New or changed agent definitions (`agents/*.md`)
- New or changed skill definitions (`skills/*/SKILL.md`)
- Pipeline/orchestration changes (routing tiers, stage sequences, gate protocol)

> API endpoints are excluded — they are covered by Swagger UI / OpenAPI annotations.

**Where it writes:** Prioritises existing `/docs` reference files → `README.md` sections → inline JSDoc/GoDoc → `CHANGELOG.md` → creates `docs/configuration.md` as last resort. Also evaluates whether changes warrant updates to `agent_docs/` using the "wrong decision" test — would an agent reading the current `agent_docs/` make an incorrect decision because of this change? May **create new files** inside an existing `agent_docs/` directory (e.g. `agent_docs/project-patterns.md`, `agent_docs/decisions.md`) when architectural patterns or design decisions flagged by scout or architect are worth persisting.

**Format:** Matches the existing doc style exactly (tables, headings, vocabulary). Uses standard table formats for env vars, config keys, CLI flags, and structured blocks for events.

**Output:** A `## Status: DONE` report listing surface detected, files updated, anything intentionally skipped, and notes on doc infrastructure.

---

### 🔍 Reviewer — Code Review & Security Agent
**File:** `agents/reviewer.md` | **Mode:** Subagent | **Model:** Sonnet 5.5 (`high`) | **Read-only**

Thin caller of `nitpick` with three dispatch modes. It maps the mode to a `Nitpick scope:` and follows the skill; checklists, severity and report format live in `nitpick`. Read-only on project files: it may write scratch repros under `.tmp/review-proof/` only, and its repro runners are `ask`.

**Dispatch modes:**

| Mode | Nitpick scope | When used |
|------|---------------|-----------|
| `review` | `standard` | PR reviews (URL given) and local branch reviews |
| `security` | `§4, security, pass-4, prove` | Direct route for security requests |
| `full` | `standard, security` | Stage 6 of the full pipeline |

**PR proving phase 2:** dispatched with `snapshot:`, `head_sha` and a candidate list, it runs only PROVE against the snapshot and returns an addendum with the recomputed verdict.

**Skill loading:**
- PR URL given → loads `pr-review` skill (chains `nitpick` internally) plus the PR host's skill if one is installed (GitHub works with `gh` out of the box). PR review is read-only: findings are reported, never posted.
- Local review (no URL) → loads `nitpick` directly

**Review lenses (`standard` scope):**
- Spec compliance — all acceptance criteria met, no deviations from plan
- Correctness — logic errors, null handling, race conditions, type safety, edge cases
- Architecture adherence — project patterns respected, no circular deps, proper layering
- Test coverage — tests for every criterion, correct assertions, error paths tested
- Code quality — readability, naming, DRY, SOLID, maintainability
- Performance — O(n²) algorithms, N+1 queries, unbounded caches, unnecessary re-renders

**Security scan (`security` scope; security / full modes):**
- Secrets — hardcoded passwords, API keys, credentials, private keys
- Injection — SQL, XSS, command injection, path traversal, template injection
- Auth/Authz — missing authentication/authorization, insecure sessions, JWT issues
- Data exposure — PII in logs, verbose errors, missing encryption, sensitive data in URLs
- Dependencies — `npm audit`, `pip audit`, `trivy`, `grype` for known CVEs
- Infrastructure — containers as root, missing K8s resource limits, permissive RBAC, insecure TLS

**Severity:** Critical (blocks merge) / Important (should fix) / Suggestion (optional)

**Verdict:** `APPROVED` / `CHANGES_REQUESTED` / `COMMENT` per the scope rules (see `nitpick`); `security` mode reports `Security: PASS|FAIL` only

**Skills it loads:** `nitpick`, `pr-review` (PR URL), the PR host's skill, if installed

---

### 🚀 Deployer — DevOps & Build Verification Agent
**File:** `agents/deployer.md` | **Mode:** Subagent | **Model:** Haiku 5.5 (`high`)

Verifies that everything builds and passes before delivery, and handles standalone DevOps tasks.

**Pipeline role (DELIVER stage):**
1. Build check — detects build system and runs it
2. Test check — runs the full test suite
3. Lint check — runs linters/formatters if configured
4. Type check — runs `tsc`, `mypy`, etc. if applicable
5. Integration check — runs integration tests if available

**Standalone DevOps:** Can modify Helm charts, Docker files, CI configs (with approval), debug build failures, set up new pipelines, configure monitoring.

**Skills it loads:** `dev-workflow` (plus the code host's CI/CD skill, if installed)

---

---

## Skills

Skills are focused instruction documents that agents load on demand. They are kept separate from agent definitions so their logic can be reused across multiple agents without duplication.

> **Integration skills:** Skills for a specific PR host, issue tracker, internal knowledge base or release/backport workflow are intentionally **not** part of this repo. Agents refer to them by role ("if a skill for X is installed, load it") — see [Extending](#extending).

---

### 🔄 orchestration
**Path:** `skills/orchestration/`

Pipeline workflow enforcement for the Conductor. Defines the gate protocol (summarize → present → ask → wait), routing override prefixes (`[[LIGHT]]`, `[[FULL]]`, `[[DIRECT:x]]`), checkpoint protocol (`.tmp/pipeline-state.yaml`), session context tracking via the todo tool, parallel dispatch rules, and error recovery actions (`DONE`, `DONE_WITH_CONCERNS`, `NEEDS_CONTEXT`, `BLOCKED`). Also specifies which other skills to load before dispatching each type of agent.

**Sibling files** (linked from `SKILL.md`, read on demand to keep the always-loaded skill small): `SCOUT-PROMPT-FORMAT.md` (scout dispatch prompt), `DISCOVER-REPORT-FORMAT.md` (scout findings structure), `RESEARCH-LOOP-PROMPT-FORMAT.md` (PLAN research-loop dispatch prompt), `PIPELINE-STATE-FORMAT.md` (`.tmp/pipeline-state.yaml` schema). Lazy-loaded only when needed: `PR-PROVING-FORMAT.md` (conductor, on a `#### PR proving request` block) and `DOCUMENTER-FORMAT.md` (read by the documenter per section).

**Loaded by:** `conductor`

---

### 🌿 dev-workflow
**Path:** `skills/dev-workflow/`

Generic development workflow conventions. Project conventions (AGENTS.md, CONTRIBUTING, CI/commit hooks) always win; a skill with the same ID installed later replaces this one. Covers the full lifecycle:
- Branch naming: `feature/<id>-short-description` / `bugfix/<id>-short-description` (`<id>` = issue key if the project uses one)
- Conventional Commits (`type(scope): subject`); ticket trailer only if the project requires one
- Pre-commit checks (linters, unit tests; integration tests and service start only after asking)
- Pre-PR checklist (migrations, module/API surface, tests, docs), draft PRs, no merge commits

**Loaded by:** `scout`, `deployer`, and any implementer working on a full feature branch

---

### 🧪 tdd
**Path:** `skills/tdd/`

Enforces strict test-driven development. The iron law: **no production code without a failing test first**.

- **RED–GREEN–REFACTOR** cycle, repeated for every acceptance criterion
- Arrange-Act-Assert (AAA) test structure
- Rationalization table: pre-empts common AI excuses for skipping tests ("it's too simple", "I'll add them later", etc.)
- Framework detection: Vitest, Jest, Go test, pytest, JUnit, Cargo test — auto-detects from project config files

**Loaded by:** `coder`

---

### 📐 coding-standards
**Path:** `skills/coding-standards/`
**Structure:** `SKILL.md` (stack-neutral core: override order, Phase 0 discovery, core rules R4, R5, R7, R8, R12–R15, STOP gate) plus `references/stack-{jvm,node,go,rust}.md` (R1–R3, R6 and `<id>-cs-<n>` rules per stack) and `references/project-override.example.md`.

Project coding conventions. The first rule: **read the project first** — override order: project `AGENTS.md`/`CLAUDE.md`, then a root `CODING-STANDARDS.md` (`<ID>: off`, `R7`/`R14` limits, `P-CS…` additions), then formatter/linter configs (rule is BY TOOL), then this skill.

Core covers:
- Error handling (never swallow, typed errors, fail fast, log at the boundary)
- Logging (use project logger, correct levels, structured context, never log secrets/PII)
- Functions (single responsibility, ≤30 lines, ≤4 params, early returns), comments (why, TODO with ticket), line length, static analysis (R15)
- Project workflow conventions (commit/branch format, migrations) — always deferring to the project

**Loaded by:** `coder`, via `impl-protocol`, for application source (docs/config/IaC-only subtasks load nothing): the matching `references/stack-<id>.md` if `ai-stack --files <subtask files>` names one, core only otherwise. `nitpick` shares only the rule IDs, not the files.

---

### 🔧 impl-protocol
**Path:** `skills/impl-protocol/`

Shared implementation protocol for all implementer agents (coder, infra). Centralises the steps that were previously duplicated in every agent definition:

1. **Understand** — read the subtask (own YAML file by path in Tier 3, inline in Tier 2); identify files to modify, acceptance criteria, test requirements
2. **Read context** — check for locally checked-out dependencies named in the project's `AGENTS.md` (Glob/find), read existing code in the same package before writing anything
3. **Implement** — domain-specific; defined in each agent's body or conductor prompt
4. **Write tests** — domain-specific; defined in each agent's body or conductor prompt
5. **Self-review** — correctness, tests pass, then for `coder` the coding-standards STOP gate and lint/checkstyle zero violations, for `infra` the Infra Checklist (Security, Idempotency, Conventions, Validation; each PASS / FIX APPLIED / `N/A — <reason>`), and no regressions
6. **Report** — return structured status (`DONE` / `DONE_WITH_CONCERNS` / `NEEDS_CONTEXT` / `BLOCKED`) with change summary

Also defines what NOT to do: no swallowed exceptions, no hardcoded secrets, no `TODO` comments without issue references, no skipping tests.

Loads `coding-standards` conditionally ("if not already loaded") for `coder` only; `infra` reports an Infra Checklist instead.

**Loaded by:** `infra`, `coder`

---

### 🔎 nitpick
**Path:** `skills/nitpick/`

Structured review process: three stack-neutral checklist passes (18 sections), a Stack pass, then Pass 4 and PROVE. `SKILL.md` is a router; each pass and the stack pack live in `references/` and are read only when that pass starts. Passes collect findings; PROVE plus one reporting threshold filter them.

- **Pass 1 — Quick Checks** (§1–7): scope, correctness, tests, security, quality, performance, conventions
- **Pass 2 — Deep Analysis** (§8–12): code paths and callee tracing, compatibility and rollout, missing user-facing docs (Important)
- **Pass 3 — Patterns & Best Practices** (§13–17)
- **Stack pass** (`references/stack-jvm.md`): read only when a changed file is a source or build file of a stack that has a build file in its directory or a parent; the Scope line shows `stack: jvm (pom.xml)` or `stack: none`. The JVM pack holds `jvm-1…9`, incl. **`jvm-9`**: a changed JVM source file (`.java`/`.kt`/`.kts`/`.groovy`, classes and tests) over 300 lines gets a Suggestion, over 600 an Important (never Critical); JVM only, Gradle build scripts and generated/vendored sources exempt. Other stacks add `references/stack-<id>.md` (see `AGENTS.md`).
- **Pass 4 — Review Rules** (§18): global `~/.config/ai/review-rules.md` (IDs `G…`), then project-root `REVIEW.md` (IDs `P…`, read from the base branch in PR reviews); the later source wins. Rules may add checks and recalibrate severity, never disable evidence gating or read-only rules. No rules → Pass 4 is skipped with one line.
- **PROVE** (`references/prove-core.md` always; `references/prove-exec.md` only with a Critical candidate): bounded hunt (≤10 hypotheses, needs Pass 2), classification, static proof, execution, cleanup, promotion proposals (`T1…`)
- **Security scan** (`references/security-scan.md`): only when `security` is in scope

**Scope** is passed as plain text (`Nitpick scope: …`); default `standard` = Passes 1–3 + Stack pass + Pass 4 + PROVE. Items: `standard | pass-1 | pass-2 | pass-3 | stack | pass-4 | §N | security | prove`. The output always has a `Scope: ran …; skipped …; stack: …; n/a: …` line. Verdicts: APPROVED needs `standard`; the security-mode scope reports `Security: PASS|FAIL` only; any other partial scope yields at most COMMENT (CHANGES_REQUESTED stays possible with a PROVEN Critical).

**Evidence gating:** only PROVEN findings may be Critical (`PROVEN (static)` when the cited text is the defect). UNPROVEN ones are at most Important under "Needs human review". Repros run only for Critical candidates (≤5) in `.tmp/review-proof/` (gitignored in this repo; PROVE warns in projects that don't ignore it) and only when the caller allows execution; otherwise the finding stays UNPROVEN with a proposed repro. Important behavioral findings get a written failure scenario.

Defines three severity levels:
- **Critical** — blocks merge (production defect, security flaw, data loss risk, contract mismatch)
- **Important** — should fix (quality degradation, future risk, swallowed exceptions, missing user-facing docs)
- **Suggestion** — optional (minor improvements, style preferences)

Also defines anti-patterns to avoid, each with its alternative: rubber-stamping, severity inflation, scope creep or blocking on preference, no-context criticism, unproven severity or padding.

**Loaded by:** `reviewer`

---

### 🔗 pr-review
**Path:** `skills/pr-review/`

Full end-to-end pull request review. Chains `nitpick` internally and fetches the PR read-only (GitHub via `gh`; other hosts via an installed host skill). Review rules (global `review-rules.md`, project `REVIEW.md` from the base branch) are applied through `nitpick` Pass 4.

**Workflow:** Detect host → fetch PR data (read-only) → run `nitpick` (passes the scope through; no code execution without consent) → optional PR proving → compile report and present it to the user. Never posts comments. The report template holds only PR-specific parts (header, summary, verdict); the Findings structure comes from `nitpick`.

**PR proving mode (opt-in, Step 3b):** only when Critical behavioral candidates remain unproven. The user is asked first; a snapshot is **not a sandbox** (repros run with your user's permissions, home dir and network). On yes, the snapshot is downloaded (`git fetch pull/<N>/head` + `git archive`, pinned to `headRefOid`; no worktree, no dependency install) into `.tmp/review-pr-<N>/`. The reviewer then proves the candidates (phase 2) with repros in `.tmp/review-proof/pr-<N>-…`. The snapshot is deleted only after the user confirms. When `pr-review` cannot ask directly, it ends the report with a `#### PR proving request` block and the calling session (conductor) asks and downloads.

**Loaded by:** `conductor` (when PR URL is given), `reviewer` (conditionally when given a PR URL)

---

### 📋 task-schema
**Path:** `skills/task-schema/`

YAML schema definitions for the task files created by the Dispatcher and consumed by the Conductor.

Defines the structure of:
- `tasks.yaml` — coordinator file (feature name, plan reference, parallel batch graph, mutable status — only the Conductor writes to this after each subtask completes)
- `subtask_NN.yaml` — individual task (id, title, goal, suggested agent, dependencies, parallel flag, files to modify/read, acceptance criteria, test requirements); write-once, no status field

Also defines agent assignment rules (file extension → agent), batch construction rules (≤4 tasks/batch, no shared `files_to_modify` in the same batch), and the conductor's consumption protocol.

**Loaded by:** `dispatcher`

---

### 📂 init-deep
**Path:** `skills/init-deep/`

Generates hierarchical `AGENTS.md` files throughout a project tree so agents have local context without re-exploring from scratch. The root `AGENTS.md` is always created; subdirectories are scored by complexity (file density, module boundaries, unique conventions) and only get their own file if the score exceeds the threshold.

**Modes:** `/init-deep` (update — add/refresh where warranted), `/init-deep --create-new` (delete all and regenerate from scratch), `--max-depth=N` (default: 3).

**Workflow:** Discovery (bash analysis + scout subagents in parallel) → scoring → **Phase 2b: agent_docs generation** (when rich doc sources exist) → generate root `AGENTS.md` → dispatch `coder` subagents for subdirectory files in parallel → review and deduplicate.

**Phase 2b — agent_docs:** When the project has rich documentation sources (README > 200 lines, `/docs` dir, large `.md` files), applies the "would removing this cause agent mistakes?" test. If yes, creates `agent_docs/` at the project root with deep-topic files (`pipeline.md`, `agent-catalog.md`, `skill-catalog.md`, etc.) and adds a `## DEEP DIVES` section to the root `AGENTS.md` pointing to them.

**Loaded by:** `conductor` (when the user runs `/init-deep` or asks to generate `AGENTS.md` files)

---

### 🔥 grill-with-docs (+ grilling, domain-modeling)
**Path:** `skills/grill-with-docs/`, `skills/grilling/`, `skills/domain-modeling/`

`grill-with-docs` is a thin wrapper that loads two skills and follows both:

- **`grilling`** — relentless interview as a *design tree*: each round asks the whole **frontier** (all questions whose prerequisites are settled), numbered, each with a recommended answer; facts are looked up by a fresh-context subagent, never asked of the user. Done when the frontier is empty and the user confirms shared understanding.
- **`domain-modeling`** — challenges terms against `GLOSSARY.md` (or `GLOSSARY-MAP.md` for multi-context repos), sharpens fuzzy language, stress-tests with concrete scenarios, cross-references the code, updates the glossary inline (format in `GLOSSARY-FORMAT.md`), and offers ADRs sparingly (format in `ADR-FORMAT.md`).

**Loaded by:** `conductor` (when user grills a plan)

---

### 🖼️ show-me
**Path:** `skills/show-me/`

Explains the current topic visually with the smallest sufficient view: pseudocode, call trees, component/file trees, Mermaid, diffs, or one focused HTML artifact (written to `.tmp/show-me/`, opened with `open`/`xdg-open`). User-triggered ("show me", "visualize this").

**Loaded by:** `conductor` (direct route), `architect` (optional, for comparing approaches)

---

### 🖧 herdr
**Path:** `skills/herdr/`

Controls Herdr, a terminal multiplexer / agent workspace CLI. Lets an agent inspect and create workspaces, tabs and panes, run commands, read output, and drive other agents via the `herdr` CLI. Requires `HERDR_ENV=1` (running inside a Herdr-managed pane).

**Loaded by:** any agent, only when the user explicitly mentions Herdr (never merely because a task could benefit from a background terminal or parallelism)

---

### 🔎 ast-grep
**Path:** `skills/ast-grep/`

Structural code search/refactor guide: translates queries into ast-grep rules and runs them with the `ast-grep` binary (never `sg`). Vendored from https://github.com/ast-grep/agent-skill (MIT).

**Loaded by:** `scout`, `analyst`, `architect`, `coder`, `reviewer` (when writing ast-grep rules)

---

## Agent × Skill Matrix

| Skill | conductor | scout | analyst | architect | dispatcher | infra | coder | documenter | reviewer | deployer |
|-------|:---------:|:-----:|:-------:|:---------:|:----------:|:-----:|:-----:|:----------:|:--------:|:--------:|
| orchestration | ✅ | | | | | | | | | |
| dev-workflow | ✅ | ✅ | | | | | | | | ✅ |
| impl-protocol | | | | | | ✅ | ✅ | | | |
| coding-standards | | | | | | | ✅¹ | | | |
| tdd | | | | | | | ✅ | | | |
| nitpick | | | | | | | | | ✅ | |
| pr-review | ✅² | | | | | | | | ✅² | |
| task-schema | | | | | ✅ | | | | | |
| init-deep | ✅³ | | | | | | | | | |
| grill-with-docs | ✅⁴ | | | | | | | | | |
| grilling, domain-modeling | ✅⁴ | | | | | | | | | |
| show-me | ✅ | | | ✅ | | | | | | |
| herdr | ✅⁵ | | | | | | | | | |
| ast-grep | | ✅⁶ | ✅⁶ | ✅⁶ | | | ✅⁶ | | ✅⁶ | |

¹ Loaded by `coder` via `impl-protocol` (single load); `infra` does not load it
² Double-load is intentional: `conductor` loads `pr-review` to read routing instructions (e.g. platform detection, fetch steps); `reviewer` also loads it to execute the review. Each runs in a separate subagent session with no shared context.
³ Loaded when the user runs `/init-deep` or asks to generate `AGENTS.md` files
⁴ Loaded when user grills a plan (`conductor`, post-plan `[g]`)
⁵ Loaded only when the user explicitly asks to use Herdr (any agent may load it)
⁶ Loaded contextually, only when writing or running ast-grep rules

---

## Quick Reference: When to Trigger What

| You say… | Agent(s) dispatched |
|----------|-------------------|
| "review this PR https://…" | `reviewer` (mode: review) + `pr-review` skill |
| "review this code / review the changes on this branch" | `reviewer` (mode: review) |
| "security review / check for vulnerabilities" | `reviewer` (mode: security) |
| "fix the Helm chart / update the pipeline" | `deployer` (verify) or `infra` (implement) |
| "how does X work / find docs on Y" | `scout` and/or `analyst` |
| "how should I structure this?" | `architect` |
| "show me / visualize this" | `conductor` loads `show-me` skill inline |
| "grill this plan / stress-test the plan" | `conductor` loads `grill-with-docs` skill inline |
| "document this / update the README / add env var docs" | `documenter` |
| "implement [complex multi-file feature]" | Full 7-stage pipeline |

---

## Installation

```bash
ai/install-opencode.sh
```

Per-entry symlinks (shared helpers in `ai/lib/portable.sh` and `install-common.sh`); a conflicting real file or a missing source makes the installer fail, `--check` reports without changing anything. Re-run after adding an agent, skill, rule or command. Claude Code: `ai/install-claude-code.sh` links settings, hooks, themes and skills into `~/.claude/` and generates the agents into `~/.claude/agents/` with `ai/lib/gen-claude-agents.sh` (`GENERATED` marker, never hand-edit; read-only agents get an `agent-write-guard.sh` frontmatter hook; see `agent_docs/decisions.md`) (`--replace-settings` backs up and replaces a real `settings.json`). First install, verify and local extension: [GETTING-STARTED.md](GETTING-STARTED.md). Changing this repo (skills, agents, helpers, checks): [CONTRIBUTION.md](CONTRIBUTION.md).

Commands: both installers link the executables from `scripts/` and `ai/bin/` into `~/.local/bin` (put it first on `PATH`; `.zshrc` does). `scripts/` (macOS + Linux, except `zoom-update`, which is Linux (deb-based) only): `jdtls`, `typescript-language-server`, `claude-usage`, `zoom-update`.

### Commands (`scripts/`)

Installed into `~/.local/bin` by both installers (`--check` previews). A first-on-`PATH` `~/.local/bin` shadows editor-managed LSPs of the same name (e.g. nvim's mason `jdtls`); see `agent_docs/decisions.md`.

| Command | Usage and environment |
|---------|-----------------------|
| `claude-usage` | Prints the usage of the Claude account. Token sources, first hit wins: `CLAUDE_OAUTH_TOKEN`, `$CLAUDE_CONFIG_DIR/.credentials.json` (else `~/.claude/.credentials.json`), macOS Keychain (`security find-generic-password -s <service> -a $USER -w`, token = `claudeAiOauth.accessToken`, empty counts as none). Env: `CLAUDE_KEYCHAIN_SERVICE` (default `Claude Code-credentials`; with `CLAUDE_CONFIG_DIR` set the service gets the community-documented suffix `-<sha256(dir)[:8]>`), `CLAUDE_KEYCHAIN_TIMEOUT` (seconds, default 10), `CLAUDE_USAGE_URL` (tests only: `file://` or loopback http(s), anything else is refused), `CLAUDE_USAGE_CACHE_TTL` (seconds, default 300; inf/nan/invalid → 300; ≤0 disables the cache and the failure marker). Redirects are refused and proxies ignored; no User-Agent is sent (urllib's default is removed; live acceptance confirmed 2026-11-30: HTTP 200; `utilization` is a 0–100 percentage, matches `limits[].percent`; seen live: `extra_usage` present with `is_enabled: false` and null amounts). Renderable responses are cached in `${XDG_CACHE_HOME:-~/.cache}/claude-usage/usage-<id>.json` (absolute `XDG_CACHE_HOME` only; no token; `<id>` covers config dir, credentials/keychain source (incl. account name, `unknown` if USER/LOGNAME and passwd entry are missing; not darwin-only), URL, env-token hash, not a re-login in the same config dir; files are read/written as UTF-8 and an unreadable, undecodable or failed cache/marker is ignored, never fatal; dir must be owned by the user with no group/other permission bits (created 0700), a regular file or dangling symlink at its path counts too, else no cache and one stderr line `claude-usage: cache disabled (<dir>: <reason>)`, e.g. `(<dir>: not a directory)`; future-dated files ignored) and a fresh one is served without token lookup or request. On a transient failure (429/5xx, network, timeout, bad body) a cache under 24 h old is printed as `<output> ?` with `claude-usage: stale data (<reason>)` on stderr; a `usage-<id>.fail` marker (error text) then blocks requests for min(60, TTL) s: stale cache or, without one, exit 1 with `<error> (backing off)`. 401/403/404, other 4xx, 3xx (301/302/303/307/308 get `(redirect refused)`, others such as 300/304 the plain `API error <code>: <reason>`) and a missing token exit 1 without marker. Percentages are clamped to 0–999, bad amounts are `Invalid response`, error text is capped at 200 chars. `utilization` is read as a 0–100 percentage (unverified against a live response) |
| `zoom-update [--check-only]` | Linux (deb-based) only; exits 1 on any other OS. Downloads the `.deb`, verifies the gpg signature against pinned keys (again right before `sudo dpkg -i`). `--check-only` prints the remote version and does nothing else. Env: `ZOOM_VERSION_URL` (version lookup, tests) |
| `jdtls` | JDT LS wrapper (one `-data` dir per Claude session). Env: `JDTLS_HOME` (install dir), `JDTLS_JAVA_HOME` (JDK for jdtls only; wins over `JAVA_HOME`, then `.sdkmanrc`, then `PATH`), `JDTLS_WORKSPACE` (cache dir), `JDTLS_PROJECT_DIR` (where to look for `.sdkmanrc`), `CLAUDE_SESSION_ID` (letters, digits, `. _ + -` only) |
| `typescript-language-server` | Runs the TS 7 native LSP (`tsc` must be on `PATH`). Env: `TSGO_BIN` (binary override) |

### Dev tooling

| Command | Purpose |
|---------|---------|
| `ai/bin/ai-doctor` | Checks the installed setup (links, hooks, `settings.json`, herdr fail-soft command); WARNs on drift |
| `ai/bin/ai-stack` | Detects the stacks (jvm, node, go, rust) of a set of files |
| `ai/bin/ai-changes` | Prints the changed-file manifest vs a base revision as TSV |
| `ai/bin/ai-review-check` | Validates a nitpick report draft against the report format |
| `ai/bin/ai-pipeline` | Conductor/dispatcher helper: `init`, `paths`, `tasks-lint` |
| `ai/bin/ai-fingerprint` | Prints project facts (languages, stacks, build/lint/CI/IaC files, test dirs) |
| `ai/bin/ai-commit-check` | Checks a commit message and branch name against `dev-workflow` |
| `ai/check.sh` | Runs all repo checks (lint, static checks, tests); `-j N` parallel jobs, `--quick` skips the slow suites (~40 s vs ~2 min), `--strict` turns a SKIP of python3/jq/shellcheck into FAIL; env `TEST_STATIC_JOBS` sets the parallel cases inside `test-static.sh` (default 2, 1 when `-j` >= 8) |
| `ai/lib/lint-ai.py` | Lints agents, skills and docs (`upstream-skills.txt` lists unchanged upstream skills) |

Dev dependencies: `python3` (stdlib only) and `jq`; shellcheck is optional (SKIP, or FAIL with `--strict`). Ruby is not used, and perl only by `ai/evals/nitpick/lib-validity.sh` (live eval runs, not `check.sh`). Tests live under `ai/tests/` (`bin/`, `lib/`, `hooks/`; shared helper `lib.sh`), except those of the root `scripts/`: `tests/scripts/` (same helper). How to add and check changes: [CONTRIBUTION.md](CONTRIBUTION.md).

| Source | Target |
|--------|--------|
| `ai/agents/*.md` | `~/.config/opencode/agents/` |
| `ai/skills/*/` | `~/.config/opencode/skills/` |
| `ai/rules/*.md` | `~/.config/opencode/rules/` (loaded via `instructions`) |
| `config/opencode/opencode.jsonc` | `~/.config/opencode/opencode.jsonc` |
| `config/opencode/cli.json` | `~/.config/opencode/cli.json` |

Config changes apply without a restart (`/reload` forces it). The conductor is the `default_agent`.

### Permissions

Each agent's `permissions` list is appended **after** the global list in `opencode.jsonc`; the last matching rule wins.

- **Global:** shell commands ask by default, a read-only set is allowed, destructive commands (`rm`, `sudo`, force pushes, `kubectl apply`, `terraform apply`, …) always ask. Access outside the project asks. `.env`, `*.env.*`, `*.http` and `*.secrets` cannot be read or edited (`*.template` / `*.example` are fine).
- **Per agent:** read-only agents deny `edit` (except their `.tmp/…` output folder) and deny `shell` except an explicit allowlist; only the Conductor may use `subagent`; MCP tools of installed integrations are not restricted per agent unless you add rules (see Extending).

### Models

`claude-agent/opus`, `claude-agent/sonnet` and `claude-agent/haiku` are aliases that currently resolve to Opus 5.5, Sonnet 5.5 and Haiku 5.5. The provider offers no pinned 5.5 IDs, so a newer release would move them. The root `model` in `opencode.jsonc` cannot carry a variant, so each agent sets its own (`#medium` / `#high`) in its frontmatter.

| Agent | Model |
|-------|-------|
| architect | `claude-agent/opus#medium` |
| reviewer | `claude-agent/sonnet#high` |
| conductor, analyst, coder, infra | `claude-agent/sonnet#medium` |
| scout, dispatcher, deployer, documenter | `claude-agent/haiku#high` |

## Extending

This repo is deliberately company-neutral. To layer company or project specifics on top (e.g. from a private repo) without editing these files:

| Need | How |
|------|-----|
| PR host, issue tracker, wiki, internal knowledge base, release/backport workflow | Install a skill for it into `~/.config/opencode/skills/`. Agents load such skills by role when they are present. |
| Replace a generic skill (`dev-workflow`, `coding-standards`, `nitpick`, …) | Install a skill with the **same ID** (symlink with `ln -sfn` overwrites the link). |
| Global review rules (`G…`) | Lives outside this repo; symlink `~/.config/ai/review-rules.md` to your rules file manually (installers do not link it; `ai-doctor` WARNs when missing). `nitpick` Pass 4 reads it. Single slot — a different file linked there replaces it. Never place it in a skill dir or `~/.config/opencode/rules/`. |
| Project review rules (`P…`) | Add a `REVIEW.md` at the project root; `nitpick` Pass 4 reads it (from the base branch in PR reviews) after the global rules, so it wins on conflict. |
| Project conventions, local dependency paths | Put them in the project's `AGENTS.md`, or ship a project skill; `nitpick` and `coding-standards` defer to them. |
| MCP servers (e.g. an internal catalog) | Add `mcp.servers` in a config file of the private repo (OpenCode merges config files). Remember OAuth sign-in via `/mcps`. |
| Extra shell allow/ask rules | Add a `permissions` array in that config (global rules apply before agent rules) or `agents.<id>.permissions` to extend one agent — agent permission rules append. |
| Extra agents | Drop more `agents/*.md` files into `~/.config/opencode/agents/`. |

---

## Credits & Sources

Some skills were taken from, or are adapted from, public repositories. Check upstream for newer versions.

| Skill(s) | Origin | Notes |
|----------|--------|-------|
| `grill-with-docs`, `grilling`, `domain-modeling` | [mattpocock/skills](https://github.com/mattpocock/skills) — [grill-with-docs](https://github.com/mattpocock/skills/tree/main/skills/engineering/grill-with-docs), [grilling](https://github.com/mattpocock/skills/tree/main/skills/productivity/grilling), [domain-modeling](https://github.com/mattpocock/skills/tree/main/skills/engineering/domain-modeling) | Synced with upstream; only change: "Skill tool" → `skill` tool, no `agents/openai.yaml` |
| `show-me` | [humanlayer/skills](https://github.com/humanlayer/skills/tree/main/plugins/show-me) | Synced with upstream v1.0.1; HTML artifacts go to `.tmp/show-me/`, OS-neutral opener, `disable-model-invocation` dropped |
| `tdd` | Appears based on the test-driven-development skill of [obra/superpowers](https://github.com/obra/superpowers/tree/main/skills/test-driven-development) | Locally extended (agent protocol, framework detection). Not synced; differs from mattpocock/skills' newer [tdd](https://github.com/mattpocock/skills/tree/main/skills/engineering/tdd) |
| `init-deep` | Appears adapted from `init-deep` of [oh-my-openagent](https://github.com/code-yeongyu/oh-my-openagent) | Locally reworked for this agent set |
| `ast-grep` | [ast-grep/agent-skill](https://github.com/ast-grep/agent-skill) (MIT) | Copied from an earlier local copy; not re-synced with upstream yet |
| `herdr` | [herdrdev/herdr](https://github.com/herdrdev/herdr/blob/master/skills/herdr/SKILL.md) | Synced with upstream, unchanged |

---

## Status Codes

All implementation and review agents return one of these statuses:

| Status | Meaning |
|--------|---------|
| `DONE` | All acceptance criteria met, tests pass |
| `DONE_WITH_CONCERNS` | Completed but potential issues found — describe them |
| `NEEDS_CONTEXT` | Missing information — specify what is needed |
| `BLOCKED` | Cannot proceed — describe the blocker |
