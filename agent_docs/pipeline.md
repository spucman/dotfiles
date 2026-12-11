# Pipeline Deep Dive

The conductor orchestrates all work through a tiered routing system. This document covers routing tiers, pipeline stages, gate protocol, skip conditions, parallel dispatch rules, and error recovery.

---

## Routing Tiers

Every request is classified into one of three tiers before any work begins.

| Tier | Name | Trigger Conditions |
|------|------|--------------------|
| **1** | Direct route | Standalone review, security scan, external research, single-file fix |
| **2** | Light pipeline | 2–4 files, same module/layer, approach obvious from existing code, no new user-facing surface, no new external dependency |
| **3** | Full pipeline | 5+ files, cross-module changes, design decisions needed, new API/env-var/event/config/CLI surface, new external dependency, user explicitly requests full workflow |

### Tier 1 — Direct Route Dispatch Table

The dispatch table (intent → agent, incl. the PLAN route and issue-tracker lookups) and the tier triggers exist once, in [`ai/agents/conductor.md`](../ai/agents/conductor.md#direct-routes--tier-1-skip-full-pipeline). The PLAN route needs the `orchestration` skill (`.tmp/reports/` setup, post-plan menu; scout dispatch template in sibling `SCOUT-PROMPT-FORMAT.md`, research-loop prompt in `RESEARCH-LOOP-PROMPT-FORMAT.md`).

**Implementation routes** (simple implementation, DevOps implementation) end like Tier 2: report the result, no automatic `documenter`, `reviewer` or `deployer` (see below).

---

### Tier 2 — Light Pipeline
```mermaid
flowchart LR
    RESEARCH["[scout / analyst if needed]"] -.-> IMPL["coder / infra"] --> DONE["report to user"]
```

No approval gates, and the conductor neither loads `orchestration` nor reads source code.

- **Research**: `scout` only if the affected files are unknown, `analyst` only for an external library/API question; both answer inline (~20 lines), no report file
- **Branch**: on the default branch, ask about creating one first (`dev-workflow` is loaded only if a branch or commit is needed)
- **Implement**: dispatch `coder` / `infra` with file paths and task text; it runs linters and tests via `impl-protocol` (no `deployer`)
- **Report**: result plus verification commands and results; `DONE_WITH_CONCERNS` / `NEEDS_CONTEXT` / `BLOCKED` are surfaced; a report without the `impl-protocol` checklist is re-dispatched (also on Tier 1 implementation routes)
- **Offered, never automatic**: `reviewer` in `security` mode for security-sensitive changes (new package dependency, auth/session/JWT, secrets or API key references, Dockerfile/K8s/Helm/Terraform/RBAC, new user-input handling); `documenter` if the implementer reports new user-facing surface (the task was bigger than Tier 2)

### Tier 3 — Full Pipeline
```mermaid
flowchart LR
    DISCOVER --> PLAN --> DIVIDE --> EXECUTE --> DOCUMENT --> REVIEW["REVIEW (reviewer, mode: full)"] --> DELIVER
```

Loop-back: if REVIEW flags a Critical issue, fixes route back to the appropriate implementer, then REVIEW re-runs.

---

## Pipeline Stages

### Pre-Flight: dev-workflow Check

**Mandatory before any Tier 3 implementation begins** (Tier 2: only if a branch or commit is needed). Load the `dev-workflow` skill when the task involves: implementing a feature or fix, creating a branch/commit/PR, writing code, or any codebase modification.

After loading dev-workflow:
1. Confirm the issue ID if the project uses an issue tracker (ask if unclear; omit if no ticket)
2. Confirm or create the correct feature/bugfix branch
3. Never delegate code until the branch exists and is confirmed

### Stage 0: Pipeline Init
```bash
mkdir -p .tmp/reports
```
Create the reports directory before dispatching any DISCOVER agents.

### Stage 1: DISCOVER
Dispatch in parallel:
- `scout` — internal codebase discovery → writes `.tmp/reports/discover-scout-{YYYY-MM-DD-HHmmss}.md`
- `analyst` — external research → writes `.tmp/reports/research-analyst-{YYYY-MM-DD-HHmmss}.md`

Scout is incremental: `AGENTS.md` / `agent_docs` are the baseline; it investigates only gaps and lists contradicted statements under "agent_docs candidates". Both return a **file path + 2–3 sentence summary**. Pass file paths to the architect — do NOT embed report content in the conductor session.

**Scout dispatch template** (always include verbatim): `ai/skills/orchestration/SCOUT-PROMPT-FORMAT.md`. Report structure: `ai/skills/orchestration/DISCOVER-REPORT-FORMAT.md`. Research-loop prompt: `ai/skills/orchestration/RESEARCH-LOOP-PROMPT-FORMAT.md`.

**Gate: ASK before proceeding to PLAN.**

### Stage 2: PLAN
Dispatch `architect` with both report file paths and the user request. The architect reads reports directly and produces a plan in `.tmp/plan/{YYYY-MM-DD}-{slug}.md` covering: approach options, affected files, risk assessment, test strategy.

#### PLAN Research Loop
**Trigger:** the architect cannot verify a decisive fact with its own read-only shell/read tools and the reports it was given (typically external/doc facts or a large internal investigation). Instead of guessing it returns `Status: NEEDS_CONTEXT`.

| Step | Who | Action |
|------|-----|--------|
| 1 | architect | Returns numbered questions, each tagged `scout` (internal) or `analyst` (external), with the expected output per question and the partial plan path (if a draft exists). Non-decisive gaps stay in the plan marked `unverified` |
| 2 | conductor | Does NOT answer them itself. Dispatches the tagged agents in parallel (`scout` / `analyst` only, as needed) with those questions; same `.tmp/reports/` timestamped file conventions as DISCOVER |
| 3 | scout / analyst | Write new report files, return path + summary |
| 4 | conductor | Re-dispatches the architect with the new report paths (in addition to the earlier ones), the partial plan path, and the user request |

**Cap:** max 2 research rounds. If the architect still returns `NEEDS_CONTEXT` after round 2, the conductor surfaces the open questions to the user. No extra user gate between rounds; the PLAN → DIVIDE gate is unchanged. The conductor tracks the round counter in session context (Tier 3: also `plan_research_rounds` in `.tmp/pipeline-state.yaml`) and, on the last architect dispatch (round 2), adds: "No further research is possible: write the plan now, mark undecidable facts `unverified`." Research prompt template: `ai/skills/orchestration/RESEARCH-LOOP-PROMPT-FORMAT.md` (questions list; report is `## Answers`).

Example: architect returns `NEEDS_CONTEXT` — *1. [analyst] Does library X v3 support streaming uploads? Output: yes/no + doc URL. 2. [scout] Which modules call `UploadService`? Output: file list.* → conductor dispatches `analyst` + `scout` in parallel → both write reports under `.tmp/reports/` → conductor re-dispatches `architect` with the two new paths → plan written.

After architect completes, **always offer the post-plan menu** — *"A plan has been created at `{plan-path}`. What would you like to do next?"* with options **[g] Grill it** (load `grill-with-docs`, stress-test the plan, then re-present the menu), **[i] Implement** (proceed to DIVIDE), **[skip]** (continue without grilling).

**Gate: ASK before proceeding to DIVIDE.**

### Stage 3: DIVIDE
Dispatch `dispatcher` with the approved plan file path. The dispatcher creates structured YAML in `.tmp/tasks/{feature}/`:
- `tasks.yaml` — coordinator file: feature metadata, batches, agent assignments, dependencies, status
- `subtask_01.yaml` … `subtask_NN.yaml` — write-once agent task files (self-contained `goal`; optional `read:` list and a quoted `plan_ref: "<plan>#<step heading>"`; no status field)

Tasks are sized by cohesion (module/file set), not minutes: merge tasks that read mostly the same files; don't split just for parallelism (each task costs ~10k tokens of skill loading).

**Gate: ASK before proceeding to EXECUTE.**

### Stage 4: EXECUTE
Read `tasks.yaml` to determine batch order and agent assignments. For each implementer, pass the path of its `subtask_NN.yaml` — the implementer reads that one file itself (never other task files).

Each implementer prompt must include:
- The subtask file path (Tier 3) or inline subtask text (Tier 2)
- Skill load instructions: `coder` → `impl-protocol`, `tdd` (`impl-protocol` loads `coding-standards` for application source: pack via `ai-stack`, core only without one); `infra` → `impl-protocol` only
- Expected return format (see Error Recovery table below)

The implementer returns `BLOCKED` with `path:line` evidence when the task or plan contradicts current source. Checklist gate per agent type: `coder` → Coding-Standards Checklist, `infra` → Infra Checklist (Security, Idempotency, Conventions, Validation; each PASS, FIX APPLIED, or `N/A — <reason>`; missing or vague checklists are rejected).

After each agent completes, update its status in `tasks.yaml`.

**Gate: ASK before proceeding to DOCUMENT.**

### Stage 5: DOCUMENT
Dispatch `documenter` with two inputs:

1. **Code surface changes** — list of changed files + implementer change summary. The documenter detects new env vars, config keys, events, CLI flags and writes/updates project docs.
2. **Discovery findings** (if any) — architectural patterns or design decisions flagged as agent_docs-worthy during DISCOVER/PLAN. Sources: (a) the plan file's "Agent Docs Findings" section (survives resume) and (b) the scout report's "agent_docs candidates" section (the conductor reads just that section via targeted read/grep of the report path). The documenter applies the wrong-decision test and writes to `agent_docs/project-patterns.md` or `agent_docs/decisions.md` as appropriate.

**Always dispatched** in Tier 3: the documenter self-detects via `git diff` and may report "No Documentation Needed". Do not pre-screen the implementer's summary; skip only if the implementer explicitly confirms the change is test-only or refactor-only.

**Gate: ASK before proceeding to REVIEW.**

### Stage 6: REVIEW
Dispatch `reviewer` in **`full` mode** (covers code review + security scan in a single pass). Modes only map to a `Nitpick scope:` (see `agent-catalog.md`); checklists, severity and PROVE live in the `nitpick` skill. Always pass `base_commit` (captured before the first implementer dispatch), the plan path (`plan_ref`) and the tasks dir. The reviewer starts from `git diff <base_commit>` **and** `git status --porcelain --untracked-files=all`, reading untracked (`??`) files too: implementer-created files are untracked until DELIVER, so the diff alone misses them.

If reviewer flags a **Critical** issue:
1. Present findings to user
2. Ask whether to fix or override
3. Route fixes to the appropriate implementer, then re-dispatch `reviewer`

**Gate: ASK before proceeding to DELIVER.**

### Stage 7: DELIVER
Dispatch `deployer` to verify builds and tests pass.

Present final summary with options:
1. Merge locally
2. Create a PR (load `dev-workflow` skill for branch/commit conventions)
3. Keep branch for further work
4. Discard changes

Also offer to delete this feature's `.tmp/{reports,plan,tasks}` files.

---

## Stage Skip Conditions

Tier 3 only. The conductor may autonomously skip stages — no user confirmation needed for autonomous skips.

| Stage | Skip when |
|-------|-----------|
| DISCOVER — scout | Conductor has sufficient context: exact files named, change clearly scoped |
| DISCOVER — analyst | No external library involved, no internal knowledge-base lookup needed (or none installed), purely internal change |
| DOCUMENT | Only if the implementer explicitly confirms the change is test-only or refactor-only (otherwise always dispatched; documenter self-detects) |
| REVIEW (both passes) | Non-code changes (docs, config, CI-only); OR user explicitly skips + confirms |
| DELIVER | Docs-only or tests-only changes; OR user explicitly skips + confirms |

---

## Gate Protocol

Gates apply to Tier 3 and the PLAN route. At each gate:
1. Summarize what the previous stage produced
2. Present key findings or artifacts to the user
3. Ask explicitly: *"Proceed to [next stage]?"* or *"Would you like changes?"*
4. Wait for approval before dispatching the next agent

### Gate Bypass

When the user says "skip review" or "just do it":
1. Confirm: *"You want to skip the [stage] gate. This means [consequence]. Confirm?"*
2. Only proceed if they confirm again
3. Log that the gate was bypassed in session context

---

## Routing Override Prefixes

Users can override tier classification at the start of any message with `[[LIGHT]]` (Tier 2), `[[FULL]]` (Tier 3) or `[[DIRECT:agent-name]]` (named agent, no pipeline logic); the table is in [`ai/agents/conductor.md`](../ai/agents/conductor.md#routing-override-prefixes).

When a prefix is present, the conductor acknowledges it explicitly before routing:
> *"Routing override detected: [[FULL]] — running full pipeline."*

Overrides do **not** bypass gate confirmations — with `[[FULL]]` the user still approves each stage transition.

---

## Checkpoint Protocol

The conductor writes `.tmp/pipeline-state.yaml` after completing each stage. This enables resuming a pipeline after a session break without losing progress.

### File location
`.tmp/pipeline-state.yaml` (one file per active pipeline; overwritten after each stage)

### Schema
```yaml
feature: auth-service-refactor
tier: 3
stage: EXECUTE
started: 2026-04-14T10:30:00Z
updated: 2026-04-14T11:15:00Z
branch: feature/PROJ-123-auth-refactor
base_commit: 3f9c2ab            # `git rev-parse HEAD` captured after branch confirmation, right before the first implementer dispatch; reviewer diffs from here
reports:                        # scout/analyst report paths
  - .tmp/reports/discover-scout-20260414T1032.md
  - .tmp/reports/research-analyst-20260414T1032.md
plan_ref: .tmp/plan/2026-04-14-auth.md
tasks_ref: .tmp/tasks/auth-service/tasks.yaml
stages_completed: [DISCOVER, PLAN, DIVIDE]
stages_pending:   [DOCUMENT, REVIEW, DELIVER]
```

Single source of truth: `ai/skills/orchestration/PIPELINE-STATE-FORMAT.md` (this example mirrors it). Tier 2 has no state file.

Task status lives in `tasks.yaml` (no per-subtask progress in the state file). The architect writes "Agent Docs Findings" into the plan file so they survive resume.

### Write rule
Write immediately after the stage gate closes (user confirmed, stage output delivered). Do not write mid-stage.

### Resume protocol
On session start, if `.tmp/pipeline-state.yaml` exists:
1. Read the file and present the in-progress pipeline state to the user
2. Ask: *"Pipeline for `{feature}` was in progress — last completed stage: {stage}. Resume from {next stage}?"*
3. If yes, proceed from the next stage using the recorded artifacts
4. If no, offer to discard `.tmp/pipeline-state.yaml` and start fresh

### Cleanup
Delete `.tmp/pipeline-state.yaml` after DELIVER completes successfully.

---

## Parallel Dispatch Rules

Dispatch uses the `subagent` tool. Subagents always run in the background; the conductor is notified when a child goes idle (never poll or sleep).

1. Verify tasks are truly independent (no shared file modifications)
2. Maximum **4 concurrent agents** at once
3. Wait for ALL agents in a batch before proceeding to the next batch
4. If any agent returns `BLOCKED`, pause the entire batch and consult the user

---

## Error Recovery

| Agent Status | Conductor Action |
|-------------|-----------------|
| `DONE` | Mark subtask complete, proceed |
| `DONE_WITH_CONCERNS` | Present concerns to user, ask whether to proceed or address |
| `NEEDS_CONTEXT` | Provide the requested context, re-dispatch the agent. Architect (PLAN): see [PLAN Research Loop](#plan-research-loop) |
| `BLOCKED` | Stop pipeline, present blocker to user, ask for guidance |
| Agent timeout / failure | Report to user, offer to retry or skip |

---

## Named Single-Agent Routes (Tier 1)

### DISCOVER route
Triggered by: *"explore the codebase"*, *"find how X works"*, *"map the architecture"*, *"what files handle Y"*
```mermaid
sequenceDiagram
    conductor->>scout: dispatch
    scout->>scout: write .tmp/reports/discover-scout-{YYYY-MM-DD-HHmmss}.md
    scout-->>conductor: file path + 2–3 sentence summary
    conductor-->>user: summary + file path for reference
```

### RESEARCH route
Triggered by: *"look up the API for X"*, *"best practices for Y"*, *"what does the Z library do"*
```mermaid
sequenceDiagram
    conductor->>analyst: dispatch
    analyst->>analyst: write .tmp/reports/research-analyst-{YYYY-MM-DD-HHmmss}.md
    analyst-->>conductor: file path + 2–3 sentence summary
    conductor-->>user: summary + file path for reference
```

### PLAN route
Triggered by: *"plan how to implement X"*, *"design Y"*, `[[PLAN]]` prefix

Load the `orchestration` skill — it contains `.tmp/reports/` setup and the post-plan menu for this route; the scout dispatch template lives in its `SCOUT-PROMPT-FORMAT.md` sibling file.
```mermaid
sequenceDiagram
    par parallel
        conductor->>scout: dispatch
    and
        conductor->>analyst: dispatch
    end
    scout->>scout: write .tmp/reports/ (timestamped)
    analyst->>analyst: write .tmp/reports/ (timestamped)
    conductor->>architect: both report file paths + user request
    opt NEEDS_CONTEXT (max 2 rounds, no gate between rounds)
        architect-->>conductor: numbered questions tagged scout / analyst
        par parallel
            conductor->>scout: dispatch tagged questions
        and
            conductor->>analyst: dispatch tagged questions
        end
        conductor->>architect: re-dispatch with new report paths
    end
    architect->>architect: write .tmp/plan/{YYYY-MM-DD}-{slug}.md
    architect-->>conductor: file path + executive summary
    conductor-->>user: summary + file path
```
Stops before DIVIDE. If the architect returns `NEEDS_CONTEXT`, see [PLAN Research Loop](#plan-research-loop). After architect completes, always offer the post-plan menu ([g] Grill / [i] Implement / [skip]).

---

## Session State Tracking

The conductor tracks pipeline progress with the todo tool (requires `experimental.todo: true` in `config/opencode/opencode.jsonc`, already set):

```
- [completed] DISCOVER: Internal + external research done
- [completed] PLAN: Architecture plan approved (.tmp/plan/2026-03-17-feature.md)
- [completed] DIVIDE: 8 subtasks created in .tmp/tasks/feature/
- [in_progress] EXECUTE: Batch 1 (tasks 01–03) complete, batch 2 (tasks 04–06) in progress
- [pending] DOCUMENT
- [pending] REVIEW
- [pending] DELIVER
```

---

## Skill Integration Reference

Before dispatching agents, check if these skills are relevant:

| Skill | When to load |
|-------|-------------|
| `dev-workflow` | Any implementation task — branch naming, commit format, PR conventions |
| PR-host skill (if installed) | PR operations on a non-GitHub host; load before using that host's CLI |
| Code-host CI skill (if installed) | CI/workflow runs, checks, releases (e.g. GitHub Actions) |
| Issue-tracker / wiki skill (if installed) | Ticket or wiki lookups |
| Internal knowledge-base skill (if installed) | Internal component/ownership lookups (analyst) |
| Backport/release skill (if installed) | Hotfix or backport to release branches |
| `pr-review` | Full end-to-end PR review, read-only — findings reported to the user, never posted (chains `nitpick` internally; passes `Nitpick scope:` through; opt-in PR proving mode: snapshot in `.tmp/review-pr-<N>/`, not a sandbox — see `skill-catalog.md`) |
| `grill-with-docs` | Stress-testing a plan against the domain model/glossary (post-plan `[g]`) |
| `herdr` | Only when the user explicitly asks to use Herdr (terminal multiplexer for agents) |

Tell the relevant agent to load the appropriate skill (via the `skill` tool) in its dispatch prompt.

Integration skills are optional and not part of this repo; check the `skill` tool's list. A skill installed under the same ID replaces a generic one (e.g. `dev-workflow`).
