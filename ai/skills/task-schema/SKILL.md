---
name: task-schema
description: >
  YAML schema definitions for structured task files used by the dispatcher
  and conductor agents. Load this skill when creating or reading task files
  in .tmp/tasks/. Triggers: "task schema", "task files", "subtask YAML",
  "task breakdown", "dispatcher".
---

# Task File Schema

This skill defines the YAML structure for task files created by the dispatcher and consumed by the conductor and implementation agents.

## Directory Structure

```
.tmp/tasks/{feature-name}/
├── tasks.yaml          # Coordinator file — batches, dependencies, status (conductor reads/updates)
├── subtask_01.yaml     # Agent task file — write-once by dispatcher, read-once by assigned agent
├── subtask_02.yaml
└── ...
```

**Separation of concerns:**
- `tasks.yaml` — mutable coordination state. Only the conductor reads and updates it.
- `subtask_NN.yaml` — immutable task context. Dispatcher writes once; each agent reads only its own file. Never updated after creation. No `status` field.

## Coordinator File: `tasks.yaml`

```yaml
feature: auth-service-refactor          # kebab-case feature name
plan_ref: .tmp/plan/2026-04-14-auth.md  # path to approved plan document
created: 2026-04-14T10:30:00Z
batches:
  - batch: 1
    tasks:
      - id: "01"
        agent: coder
        depends_on: []
        status: pending    # pending | in_progress | completed | blocked | needs_context
      - id: "02"
        agent: coder
        depends_on: []
        status: pending
  - batch: 2
    tasks:
      - id: "03"
        agent: coder
        depends_on: ["01"]
        status: pending
      - id: "04"
        agent: infra
        depends_on: ["01", "02"]
        status: pending
```

Only the conductor writes status updates to this file. No implementation agent reads or writes `tasks.yaml`.

## Agent Task File: `subtask_NN.yaml`

```yaml
agent: coder
files:
  - src/auth/service.ts
  - src/auth/service.test.ts
read:                                       # optional — context files, not modified
  - src/user/service.ts
  - src/middleware/error.ts
goal: |
  Implement the authentication service following the existing user service
  pattern in src/user/service.ts. Use tokenUtils for JWT generation.
  Return standardized error responses matching the existing error handler
  in src/middleware/error.ts.
criteria:
  - Valid credentials → JWT returned with 200
  - Invalid credentials → 401 with { error: "Invalid credentials" }
  - Expired token → 401 with { error: "Token expired", hint: "refresh" }
  - Unit tests cover all three cases
plan_ref: ".tmp/plan/2026-04-14-auth.md#Step 2: Auth service"   # optional, must be quoted
```

**Schema rules:**
- `agent` — one of: `infra`, `coder`
- `files` — exact paths to create or modify; list only files this task touches
- `read` — optional; files the implementer reads for context/patterns (not modified)
- `goal` — self-contained and concise; states what to build and the key patterns; the implementer reads this task file itself and never reads other task files
- `criteria` — specific, verifiable requirements; "Given X, when Y, then Z" format preferred
- `plan_ref` — optional `"<plan path>#<step heading>"`; always quote it (the heading contains `: `, invalid in an unquoted YAML scalar). The anchor is the plan's step heading text without the `### ` prefix (e.g. `Step 2: Auth service`). The implementer reads that plan step only if the goal is unclear

No `status`, no `estimated_complexity`, no separate `context_notes` — fold extra context into `goal`.

## Agent Assignment

| File extensions / domain | Agent |
|---|---|
| `Dockerfile`, `docker-compose`, `.yaml`/`.yml` (k8s), `.tf`, Helm, CI | `infra` |
| Everything else: UI (`.tsx`, `.css`, `.vue`, ...), server code, API routes, DB, scripts, documentation, config, unclear | `coder` |

## Task Sizing

Size by cohesion (one module / file set), not by minutes. Each task costs ~10k tokens of skill loading, so:
- Merge tasks that read mostly the same files
- Do not split only to gain parallelism
- Split only when file sets are disjoint or one task depends on another's output
- Soft upper bound: split when a task would touch more than ~8 files, span more than one module/layer, or have more than ~6 acceptance criteria. Cohesion still wins over parallelism

## Batch Rules

1. Tasks with no `depends_on` entries go in batch 1
2. Tasks depending only on batch N tasks go in batch N+1
3. Maximum 4 tasks per parallel batch
4. If >4 independent tasks exist, split into sub-batches
5. Never put tasks with shared `files` in the same parallel batch

## Status Transitions (tasks.yaml only)

```
pending → in_progress → completed
                      → blocked        (requires user intervention)
                      → needs_context  (requires more information)

blocked → pending (after blocker resolved)
needs_context → pending (after context provided)
```
