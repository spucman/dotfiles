---
name: orchestration
description: >
  Pipeline workflow enforcement for the conductor agent. Load this skill when
  orchestrating multi-agent workflows, managing pipeline stages, or coordinating
  task execution across subagents. Triggers: "orchestrate", "pipeline", "full workflow",
  "coordinate agents", "multi-agent".
---

# Orchestration Workflow

This skill defines the conductor's pipeline enforcement rules and session management.

> **Note on the scout agent:** Scout is read-only for source code. It is explicitly permitted to write research report files to `.tmp/reports/` when dispatched with a write-grant in the task prompt.

## Mandatory Pre-Flight: dev-workflow Check

This check is **mandatory** and must happen **before any implementation work begins** — before the DISCOVER stage.

### When to Load `dev-workflow`

**MUST use the `skill` tool to load `dev-workflow` immediately** if the task involves any of the following. Do not proceed until loaded:
- Implementing a feature or fixing a bug
- Working on a ticket or story
- Writing code or creating files
- Creating a branch, commit, or PR
- Starting any development task
- Any action that modifies the codebase

### When Intent is Unclear

If the user's intent is **unclear or ambiguous** — e.g. they say "do this", paste a ticket, or hand over a markdown file without explicitly saying "implement" — the conductor **must ask** before proceeding:

> "Is this a development task (new code/branch/commit)? I'll load the `dev-workflow` skill before starting."

Do not assume. Do not proceed into DISCOVER until the user confirms whether this is a development task.

### After Loading `dev-workflow`

Once the `dev-workflow` skill is loaded, the conductor must:
1. **Confirm the ticket ID** (if the project uses an issue tracker) — ask the user if it is not already present in the context
2. **Confirm or create the correct feature/bugfix branch** — do this before dispatching any implementation agents
3. **Never write or delegate any code** until the branch exists and has been confirmed

## Routing Tiers

The tier table, override prefixes, triggers and the Tier 3 stage sequence live once, in `conductor.md` (Intent Detection & Routing, Full Pipeline Stages); this skill does not repeat them. It covers Tier 3 and the PLAN route; Tier 2 runs from `conductor.md` alone.

### PLAN route (Tier 1 direct flow)
For "plan only" requests: dispatch `scout` + `analyst` in parallel (per Stage 1, skipping either under its skip condition), present the summaries and ask for approval (Stage 1 gate), then `architect` with the report paths to write a plan in `.tmp/plan/`. If the architect returns `NEEDS_CONTEXT`, run the Stage 2 research loop (no gate between rounds, max 2, last-round rule; round counter in session context only, no state file on this route). No DIVIDE, no EXECUTE. Present the plan and offer the post-plan menu (see Post-Plan Flow in conductor.md).

## Pipeline Stages & Gates

Gates apply to Tier 3 and the PLAN route. The conductor may autonomously skip stages using the skip conditions below — no user confirmation needed for autonomous skips.

```
DISCOVER ──gate──> PLAN ──gate──> DIVIDE ──gate──> EXECUTE ──gate──> DOCUMENT ──gate──> REVIEW ──gate──> DELIVER
```

### Stage Skip Conditions

| Stage | Skip when |
|-------|-----------|
| DISCOVER — scout | Conductor has sufficient context: exact files named, change clearly scoped |
| DISCOVER — analyst | No external library involved, no internal knowledge base lookup needed, purely internal |
| DOCUMENT | Implementer explicitly confirms change is test-only or refactor-only — conductor does NOT pre-screen for surface; documenter self-detects via `git diff` |
| REVIEW (both passes) | Non-code changes (docs, config, CI-only); OR user explicitly skips + confirms |
| DELIVER | Docs-only or tests-only changes; OR user explicitly skips + confirms |

### Gate Protocol

At each gate:
1. Summarize what the previous stage produced
2. Present key findings or artifacts to the user
3. Ask explicitly: "Proceed to [next stage]?" or "Would you like changes?"
4. Wait for approval before dispatching the next agent

### Gate Bypass

The user may say "skip review" or "just do it". When this happens:
1. Confirm: "You want to skip the [stage] gate. This means [consequence]. Confirm?"
2. Only proceed if they confirm again
3. Log that the gate was bypassed in the session context

## Detailed Stage Instructions

### Pipeline Init
Before dispatching any DISCOVER agents, run `ai-pipeline init <feature>`: it creates `.tmp/{reports,plan,tasks/<feature>}` and prints `base_commit` and the dirs for the state file; `ai-pipeline paths scout|analyst` prints the report names. If the command is missing, run `mkdir -p .tmp/reports .tmp/plan .tmp/tasks/<feature>` and name reports by hand (`discover-scout-` / `research-analyst-` + `YYYY-MM-DD-HHmmss.md`).

**`base_commit`:** after the branch is confirmed and right before the first implementer dispatch, capture `git rev-parse HEAD` as `base_commit`, record it in `.tmp/pipeline-state.yaml` ([PIPELINE-STATE-FORMAT.md](./PIPELINE-STATE-FORMAT.md)) and pass it to the reviewer.

### Stage 1: DISCOVER
Dispatch research agents in parallel:
- `scout` — internal codebase discovery (writes to `.tmp/reports/discover-scout-{timestamp}.md`)
- `analyst` — external research (writes to `.tmp/reports/research-analyst-{timestamp}.md`)

Both agents return a file path + 2–3 sentence summary. Pass file paths to the architect — do NOT embed report content in the conductor session.

**Scout is incremental:** `AGENTS.md` / `agent_docs` are the baseline — scout explores only gaps not covered there. Statements in them that the source contradicts go under "agent_docs candidates" in the report.

**Scout dispatch prompt:** use the template in [SCOUT-PROMPT-FORMAT.md](./SCOUT-PROMPT-FORMAT.md); scout findings follow [DISCOVER-REPORT-FORMAT.md](./DISCOVER-REPORT-FORMAT.md).

Present summaries to the user. **Gate: ASK for approval before proceeding to PLAN.**

### Stage 2: PLAN
Dispatch `architect` with the two report file paths and the user request.
The architect reads the reports directly and produces a plan in `.tmp/plan/` with approach options, affected files, risk assessment, and test strategy.

**Research loop:** if the architect returns `NEEDS_CONTEXT`, it lists numbered questions tagged `scout` / `analyst`. Do not answer them yourself: dispatch the tagged agents in parallel with those questions (same `.tmp/reports/` file conventions; prompt: [RESEARCH-LOOP-PROMPT-FORMAT.md](./RESEARCH-LOOP-PROMPT-FORMAT.md)), then re-dispatch the architect with the new report paths (and the partial plan path, if given).
- **No gate between rounds** — explicit exception to the Gate Protocol; the PLAN → DIVIDE gate is unchanged.
- Max 2 research rounds. Track the counter in session context and, in Tier 3, as `plan_research_rounds` in `.tmp/pipeline-state.yaml`, written right after each round completes (not only at gates). The PLAN route has no state file: session context only.
- On the LAST architect dispatch (round count == 2) append: "No further research is possible: write the plan now, mark undecidable facts `unverified`." If it still returns `NEEDS_CONTEXT`, surface the open questions to the user.

**Plan revisions:** do not re-dispatch the architect to revise an existing plan. The conductor edits the plan file itself (grill decisions, review findings, corrections; log under `## Decisions`). Re-dispatch the architect only for a new plan or when the chosen approach changes (see Plan Revisions in conductor.md).

Present the plan to the user. **Gate: ASK for approval before proceeding to DIVIDE.**

After the architect finishes, always offer the full post-plan menu (see Post-Plan Flow in conductor.md — includes `[g] Grill it`, `[i] Implement`, `[skip]`).

### Stage 3: DIVIDE
Dispatch `dispatcher` with the approved plan file path.
The dispatcher reads the plan and creates structured YAML task files in `.tmp/tasks/{feature}/`:
- `tasks.yaml` — coordinator file: feature metadata, batches, agent assignments, dependencies, status
- `subtask_01.yaml` through `subtask_NN.yaml` — individual agent task files (`goal` self-contained; optional `read:` list and a quoted `plan_ref: "<plan>#<step heading>"`; no status field)

Tasks are sized by cohesion (one coherent unit of change), not by time.

Present the task breakdown to the user. **Gate: ASK for approval before proceeding to EXECUTE.**

### Stage 4: EXECUTE
Read `tasks.yaml` to determine batch order and agent assignments only — do not read the subtask files yourself. For each batch, dispatch agents in parallel.

**Agents self-fetch their own subtask file.** The dispatch prompt points each implementer at its own `.tmp/tasks/{feature}/subtask_NN.yaml` path and instructs it to read that file itself for `goal`, `criteria`, `files`, and the optional `read:` / `plan_ref`. Do not embed subtask content inline in the dispatch prompt — that duplicates the YAML into the conductor's own context for no benefit, since the agent can read it directly.

For each implementer prompt include:
- The subtask file path (e.g. `.tmp/tasks/{feature}/subtask_03.yaml`) — "read this file first for your goal, criteria, and files"
- Which skills to load: `coder` → `impl-protocol`, `tdd` (impl-protocol loads `coding-standards` for application source); `infra` → `impl-protocol` only (no `coding-standards`)
- Expected return format (`DONE` / `DONE_WITH_CONCERNS` / `NEEDS_CONTEXT` / `BLOCKED` + change summary), explicitly: "self-check your own output against the criteria in the subtask file before returning DONE"

**Verification is the implementer's job, not the conductor's** — with one structural exception: the checklist section required by `impl-protocol` Step 6, per agent type — `coder` → `### Coding-Standards Checklist`, `infra` → `### Infra Checklist`. Do not re-open or re-read the agent's changed files to double-check its work — that is a redundant second verification pass and the single biggest source of conductor context bloat in multi-batch pipelines. Trust the self-reported status, gated on that one section being present:
- Report has the populated checklist for its agent type (per-item, not a bare claim; `N/A — <reason>` with a concrete reason is accepted per item) → treat status at face value:
  - `DONE` → mark subtask complete in `tasks.yaml` from the status line alone, proceed
  - `DONE_WITH_CONCERNS` → read only the concern text (not the files), present to user
  - `NEEDS_CONTEXT` / `BLOCKED` → handle per Error Recovery table below (BLOCKED may mean the task/plan contradicts current source, with `path:line` evidence — present it to the user)
- Report is missing the checklist, or it's a vague claim ("all good", "no violations found", an `N/A` without a reason) instead of a per-item record → treat as **incomplete**, not DONE: re-dispatch the same agent with "Your report is missing the {Coding-Standards Checklist | Infra Checklist} required by impl-protocol Step 6 — go back and run the self-review against your actual diff (coder: STOP gate; infra: Infra Checklist), then resend the report with that section populated." Do not silently accept it and do not paper over the gap by reviewing the files yourself.

The only case where the conductor reads changed files directly: a cross-cutting consistency check that no single implementer could self-verify (e.g. a shared naming constant used across files owned by different batches). Scope this to a targeted `grep` for the specific token, not a full file `Read`, and prefer delegating even this to a dedicated verifier/reviewer agent rather than doing it inline.

After each agent completes, update its status in `tasks.yaml`.

**Gate: ASK for approval before proceeding to DOCUMENT.**

### Stage 5: DOCUMENT
Dispatch `documenter` with two inputs:

1. **Code surface changes** — list of changed files + implementer change summary. The documenter detects new env vars, config keys, events, CLI flags, and writes/updates project docs.

2. **Agent Docs Findings** (if any) — architectural patterns or design decisions flagged as agent_docs-worthy during DISCOVER/PLAN. Sources: (a) the plan file's "Agent Docs Findings" section (survives resume), and (b) the scout report's "agent_docs candidates" section (read just that section via targeted read/grep of the report path). The documenter applies the wrong-decision test and writes notable findings to `agent_docs/project-patterns.md` or `agent_docs/decisions.md` as appropriate.

**Always dispatched** (documenter is never pre-screened out; see the DOCUMENT row in Stage Skip Conditions).

**Gate: ASK for approval before proceeding to REVIEW.**

### Stage 6: REVIEW
Dispatch `reviewer` in **`full` mode** — it covers code review and security scan in a single pass.

Reviewer inputs (`base_commit`, plan path, tasks dir, untracked files) are in conductor.md, Subagent Dispatch Protocol item 6.

**Note for reviewer:** Missing documentation for new env vars, config keys, or public API is an **Important** finding, since a DOCUMENT stage has already run.

If reviewer flags a **Critical** issue:
1. Present findings to the user
2. ASK whether to fix or override
3. Route fixes to the implementer, passing any PROVEN scratch test as the RED test and promotion target, then re-dispatch `reviewer`

UNPROVEN Critical candidates: present them; ask whether an implementer should run the proposed repro.

**Gate: ASK for approval before proceeding to DELIVER.**

### Stage 7: DELIVER
Dispatch `deployer` to verify builds and tests pass, then commit.

**When dispatching deployer for a commit, tell it to follow the `dev-workflow` skill and the project's commit conventions (CI, commit hooks, `CONTRIBUTING`).**

Present final summary with options:
1. Merge locally
2. Create a PR (load `dev-workflow` skill for branch/commit conventions)
3. Keep the branch for further work
4. Discard changes

Also offer to delete this feature's `.tmp/reports/`, `.tmp/plan/`, and `.tmp/tasks/{feature}/` files. Delete only on user confirmation.

---

## Session Context Management

Maintain a mental model of the current pipeline state. Track with the todo tool:

```
- [completed] DISCOVER: Internal + external research done
- [completed] PLAN: Architecture plan approved (.tmp/plan/2026-03-17-feature.md)
- [completed] DIVIDE: 8 subtasks created in .tmp/tasks/feature/
- [in_progress] EXECUTE: Batch 1 (tasks 01-03) complete, batch 2 (tasks 04-06) in progress
- [pending] REVIEW
- [pending] DELIVER
```

## Parallel Dispatch Rules

When dispatching multiple agents in parallel:
1. Verify tasks are truly independent (no shared file modifications)
2. Maximum 4 concurrent agents
3. Wait for ALL agents in a batch before proceeding to the next batch
4. If any agent returns BLOCKED, pause the entire batch and consult the user

## Error Recovery

| Agent Status | Conductor Action |
|-------------|-----------------|
| DONE | Mark subtask complete, proceed |
| DONE_WITH_CONCERNS | Present concerns to user, ask whether to proceed or address |
| NEEDS_CONTEXT | Provide the requested context, re-dispatch the agent. Architect (PLAN): dispatch the tagged scout/analyst, then re-dispatch the architect (max 2 rounds, see Stage 2) |
| BLOCKED | Stop pipeline, present blocker to user, ask for guidance |
| Agent timeout / failure | Report to user, offer to retry or skip |

## Checkpoint Protocol

After each pipeline stage completes, write current state to `.tmp/pipeline-state.yaml`. This allows resuming an interrupted run without restarting from scratch.

### Write after every completed stage gate

Schema and update rules: [PIPELINE-STATE-FORMAT.md](./PIPELINE-STATE-FORMAT.md). The state includes `reports` (scout/analyst report paths), `branch`, and `base_commit` (used by REVIEW); per-task status lives in `tasks.yaml`, not in the state file.

### Resume on session start

Before any routing or classification, check for `.tmp/pipeline-state.yaml` (field names: [PIPELINE-STATE-FORMAT.md](./PIPELINE-STATE-FORMAT.md)):

1. **If found:** read it and present to the user:
   > "Found interrupted pipeline for **{feature}** — last completed: **{stage}**. Remaining: {stages_pending}. Resume from **{next stage}**?"
2. **If yes:** load the artifacts from `reports`, `plan_ref` and `tasks_ref` (task status from `tasks.yaml`), check out `branch`, then continue from the next pending stage. Skip all gates for already-completed stages.
3. **If no:** delete the state file and start fresh.
4. **If not found:** proceed normally.

Delete `.tmp/pipeline-state.yaml` after DELIVER completes successfully.
