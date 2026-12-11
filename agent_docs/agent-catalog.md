# Agent Catalog

Reference for all 10 agents in the multi-agent AI coding system. Covers mode, model, permission tier (OpenCode `permissions` rules), purpose, skills loaded, dispatch trigger, and hard limits.

---

## Quick Reference

| Agent | Mode | Model | Permission Tier | Pipeline Stage |
|-------|------|-------|-----------------|----------------|
| `conductor` | primary | `claude-agent/sonnet#medium` | Orchestrator — edit denied, can dispatch subagents | Any (routes all requests) |
| `scout` | subagent | `claude-agent/haiku#high` | Read-only + `.tmp/reports/` edit; shell read-only allowlist | Stage 1: DISCOVER (internal) |
| `analyst` | subagent | `claude-agent/sonnet#medium` | Read-only + `.tmp/reports/` edit; shell read-only allowlist; webfetch/websearch not denied | Stage 1: DISCOVER (external) |
| `architect` | subagent | `claude-agent/opus#high` | Read-only + `.tmp/plan/` edit; shell read-only allowlist (scout's, reduced) + `rm`/`mv` on `.tmp/plan/*` (ask) | Stage 2: PLAN |
| `dispatcher` | subagent | `claude-agent/haiku#high` | Read-only + `.tmp/tasks/` edit; shell `mkdir` + read-only allowlist | Stage 3: DIVIDE |
| `coder` | subagent | `claude-agent/sonnet#medium` | Full implementer (global shell rules; ast-grep `-U`/`--update-all` allowed, coder only; `-i`/`--interactive` ask) | Stage 4: EXECUTE |
| `infra` | subagent | `claude-agent/sonnet#medium` | Full implementer (global shell rules) | Stage 4: EXECUTE |
| `documenter` | subagent | `claude-agent/haiku#high` | Edit allowed; shell `git diff/log/show/status`, `ls` only | Stage 5: DOCUMENT |
| `reviewer` | subagent | `claude-agent/sonnet#high` | Read-only; shell audit/read allowlist | Stage 6: REVIEW |
| `deployer` | subagent | `claude-agent/haiku#high` | Edit allowed, shell via global rules; no websearch | Stage 7: DELIVER |

> **Note:** Models are set explicitly in each agent's frontmatter as `claude-agent/<opus|sonnet|haiku>#<variant>`. The aliases currently resolve to Opus 5.5 / Sonnet 5.5 / Haiku 5.5. Haiku runs scout, dispatcher, deployer and documenter (all `high`) by user decision; it is not evaluated for these roles (scout misses are silent; see `decisions.md`).

**Permission model (OpenCode):** each agent's `permissions` frontmatter is an ordered list of `{ action, resource, effect }` rules (actions: `edit`, `shell`, `subagent`, `webfetch`, `websearch`; effects: `allow` / `ask` / `deny`). **Last matching rule wins.** Agent rules are appended after the global rules in `config/opencode/opencode.jsonc`, so a narrow `allow` after a blanket `deny` carves out an exception. Global rules (apply to every agent unless overridden):
- `shell`: `ask` by default; allow for a read-only set (`rg`, `grep`, `cat`, `sort`, `uniq`, `cut`, `tr`, `jq`, `readlink`, `test`); destructive commands (`rm`, `sudo`, `git push --force`, `git reset --hard`, `kubectl apply/delete`, `terraform apply/destroy`, `docker rm/prune`, …) always `ask`
- `external_directory`: `ask`
- File protection: `read` and `edit` denied for `*.env`, `*.env.*`, `*.http`, `*.secrets`; allowed for `*.template`, `*.example`; shell reads of these names denied in every agent (patterns, best effort)
- No MCP servers are defined in this repo; add them (and their permissions) in a config layered on top

**Claude Code mapping:** `ai/lib/gen-claude-agents.sh` generates `~/.claude/agents/<name>.md` from each agent (Claude Code agents have no `permissions` field). `model`/`effort` come from the variant; `subagent`/`webfetch`/`websearch`/`skill` denies become `disallowedTools` (`Agent`/`WebFetch`/`WebSearch`/`Skill`, so only the conductor keeps `Agent`); `edit` denied without exceptions adds `Edit, Write, NotebookEdit, MultiEdit`; `edit` denied with allow exceptions (e.g. scout, analyst, architect, dispatcher, reviewer) gets a frontmatter PreToolUse hook `agent-write-guard.sh '<glob>'…` limited to the allowed paths. The hook covers Edit/Write/NotebookEdit/MultiEdit only and is `onFailure: block`; the generator refuses guarded agents without an executable guard script. **Bash is not restricted per agent** (shell rules are not mapped; `config/claude/settings.json` allow/ask applies), so on Claude Code read-only agents are only tool-level read-only (a shell redirect can still write). Rationale: `decisions.md`.

Dispatch is via the `subagent` tool. Subagents always run in the background; the parent is notified when a child goes idle.

**Optional integration skills:** skills for a PR host, code-host CI, issue tracker, internal knowledge base or release/backport workflow are not part of this repo. Agents refer to them by role ("if a skill for X is installed, load it first"). A skill installed under the same ID replaces a generic one (e.g. `dev-workflow`, `coding-standards`, `nitpick`). See `ai/README.md` → Extending.

---

## Conductor

**Role:** Master orchestrator. Routes requests, dispatches subagents, manages pipeline gates. Never writes code.

**Model:** Sonnet 5.5 (`claude-agent/sonnet#medium`)  
**Mode:** `primary` (OpenCode: the default agent, `default_agent: conductor`; Claude Code: not the default, start with `claude --agent conductor`)

**Permission tier — Orchestrator:**
- `edit`: **deny** — never writes code itself
- `websearch`: **deny**
- `subagent`: not denied — only agent that can dispatch subagents (all others deny it)
- `shell`: global rules (ask by default, read-only allowlist allowed, destructive commands ask)
- `webfetch`, `skill`, todo tool: no agent rule (default)

**What it does:**
1. Classifies requests into Tier 1 / 2 / 3
2. Routes Tier 1 directly to a single agent, and Tier 2 to the implementer (scout/analyst first only if needed)
3. Runs the full 7-stage pipeline for Tier 3
4. Manages all Tier 3 gates — asks user approval before each stage transition
5. Tracks progress with the todo tool
6. Collects commands reported by subagents; before asking the user about whitelisting, filters out those already covered by an `allow` rule in `config/opencode/opencode.jsonc` `permissions` (or the agent's own frontmatter) — asks only about the rest
7. Passes the `Nitpick scope:` for the reviewer mode, and handles PR proving: if the reviewer's report ends with a `#### PR proving request` block, it asks the user verbatim ("…a snapshot is NOT a sandbox…"), on yes runs the download commands itself one at a time (each prompts under the global rules), re-dispatches `reviewer` with `snapshot:`, `head_sha`, the candidates and `Nitpick scope: prove (original scope: …)`, and deletes `.tmp/review-pr-<N>/` only after the user confirms. On no, the report is presented as is

**Skills it loads:**
- `orchestration` — full pipeline rules (loaded for Tier 3 AND the PLAN route; NOT Tier 2 or other Tier 1 direct routes)
- `dev-workflow` — before any Tier 3 implementation; in Tier 2 only if a branch or commit is needed
- `pr-review` — when given a PR URL
- `grill-with-docs` — post-plan `[g]` or on request
- `init-deep` — on `/init-deep`
- `herdr` — only when Herdr is explicitly requested
- Installed integration skills (by role: PR host, issue tracker / wiki, internal knowledge base, release/backport workflow) — loaded before dispatching agents that depend on them

**Hard limits:**
- Do NOT write, edit, or delete code — delegate everything
- Do NOT skip Tier 3 approval gates (even if user says "just do it" — confirm skip explicitly)
- Do NOT dispatch more than 4 parallel agents at once
- Do NOT assume subagents have prior context — include everything inline

---

## Scout

**Role:** Internal codebase research and discovery. Maps the project, finds patterns, locates relevant code.

**Model:** Haiku 5.5 (`claude-agent/haiku#high`)  
**Mode:** `subagent`

**Permission tier — Read-only:**
- `edit`: **deny** except `*.tmp/reports/*` (the ONLY permitted write)
- `shell`: deny except a read-only allowlist: `git log/show/diff/branch/status`, `ls`, `wc`, `file`, `grep/egrep/fgrep`, `cat`, `head`, `tail`, `sort`, `uniq`, `cut`, `tr`, `jq`, `column`, `nl`, `rev`, `tac`, `diff`, `stat`, `du`, `find` (`find` with `-delete/-exec/-execdir/-ok/-okdir/-fprint*/-fls` → ask). No `awk`; `git *--output*` denied; `ast-grep run|scan` allowed (search only; the write flags `-U`/`--update-all`/`-i`/`--interactive` ask)
- `subagent`, `webfetch`, `websearch`: **deny**

**What it does:**
0. Treats `AGENTS.md` / `agent_docs` as the baseline: doesn't restate them, investigates only gaps for the request, lists contradicted statements under "agent_docs candidates"
1. Detects language, framework, build system
2. Maps architecture patterns, entry points, module boundaries
3. Finds files relevant to the current task + their impact radius
4. Discovers naming/error-handling/testing conventions
5. Checks for Docker, CI/CD, deployment manifests
6. Writes full findings to `.tmp/reports/discover-scout-{timestamp}.md`
7. Returns only the file path + 2–3 sentence summary to conductor; includes an `## agent_docs candidates` section in the report flagging any patterns or decisions worth persisting to `agent_docs/`

**Skills it loads:** `dev-workflow` (for project conventions). Locates other projects via the locations named in the project's `AGENTS.md` (Glob/`find`, no cached index)

**Hard limits:**
- Do NOT modify any source files
- Do NOT run build or test commands (deployer's job)
- Do NOT make architectural recommendations (architect's job)
- Do NOT guess — if you can't find it, say so explicitly
- Do NOT pad the report with irrelevant files

---

## Analyst

**Role:** External research — library docs, API references, best practices, optional internal knowledge-base lookups (only if an integration is installed).

**Model:** Sonnet 5.5 (`claude-agent/sonnet#medium`)  
**Mode:** `subagent`

**Permission tier — Read-only + web:**
- `webfetch`/`websearch`: no agent rule (not denied, unlike all other read-only agents)
- `edit`: **deny** except `*.tmp/reports/*`
- `subagent`: **deny**
- `shell`: deny except a read-only allowlist: `git log/show`, `ls`, `grep/egrep/fgrep`, `cat`, `head`, `tail`, `wc`, `sort`, `uniq`, `awk`, `cut`, `tr`, `jq`, `column`, `nl`, `rev`, `tac`, `find` (same ask guard). Differs from scout: lacks `git diff/branch/status`, `file`, `diff`, `stat`, `du`; still has `awk`; `git *--output*` denied; `ast-grep run|scan` allowed (search only; write flags ask)

**What it does:**
1. Fetches official docs for libraries/frameworks in scope
2. Finds best practices, security guidance, migration guides
3. Optional: if an internal knowledge-base skill or MCP server is installed, loads its skill first, then queries it for internal component docs, ownership, contracts; otherwise skips and says so in the report
4. Searches open-source examples and known issues
5. Writes findings to `.tmp/reports/research-analyst-{timestamp}.md`
6. Returns only the file path + 2–3 sentence summary to conductor

**Skills it loads:** the internal knowledge-base skill, if one is installed (must be loaded before querying). Locates other projects via the locations named in the project's `AGENTS.md`

**Hard limits:**
- Do NOT modify any files
- Do NOT make architecture decisions (architect's job)
- Do NOT provide code implementations (implementers' job)
- Do NOT fabricate documentation — if not found, say so
- Do NOT fetch URLs from untrusted sources (official docs, GitHub, installed internal knowledge base only)

---

## Architect

**Role:** Architecture design and implementation planning. Produces the plan document that guides all downstream agents.

**Model:** Opus 5.5 (`claude-agent/opus#high`)  
**Mode:** `subagent`

**Permission tier — Read-only + plan write:**
- `edit`: **deny** except `*.tmp/plan/*`
- `subagent`, `webfetch`, `websearch`: **deny**
- `shell`: deny except scout's read-only allowlist minus `sort`, `uniq`, `file`, `git branch`, `git show`, and unrestricted `git diff`; keeps `git log`, `git status`, `git diff --stat|--name-only`, `diff`, `stat`, `du`, and `find` with the same ask guard; additionally `rm`/`mv` on `.tmp/plan/*` only, with `ask` (prefix pattern: extra path arguments are not excluded). Allowlists are a prefix-pattern mitigation against accidental writes, NOT a hard boundary: `git *--output*` is denied in scout, analyst, architect and reviewer, and `awk` remains in analyst/dispatcher/reviewer (scout has no `awk`); `sort` is allowed only bare or with one of `-u|-n|-r|-nr|-rn` and no arguments (stdin only: `-o`, `--output`, `--compress-program` cannot be passed); `uniq` is likewise allowed only bare or with one of `-c|-d|-u|-i` and no arguments (no output-file operand). A hard boundary would need a scanner that understands flags (tracked separately); `ast-grep run|scan` allowed (search only; write flags ask)

**What it does:**
1. Reads scout + analyst report files from `.tmp/reports/`
2. Proposes 2–3 approaches with explicit trade-offs (pros/cons, risk level, effort estimate)
3. After approach is selected, creates a detailed plan in `.tmp/plan/{YYYY-MM-DD}-{slug}.md`

**Plan contains:**
- Scope (in/out of scope)
- Architecture decisions
- Affected files table (file, action, description)
- Implementation steps (exact file paths, precise changes, test specs, dependency order)
- Test strategy
- Risk assessment table
- Rollback plan

**Quality bar:** Steps must be detailed enough that an agent with zero project context can execute them.

**Skills it loads:** None loaded by default; conductor may instruct specific skills

**Return format:**
```
## Status: DONE
### Plan
<path to .tmp/plan/YYYY-MM-DD-slug.md>
### Executive Summary
<2–3 paragraph approach overview>
### Agent Docs Findings
<Any architectural patterns or design decisions that should be persisted to
agent_docs/project-patterns.md or agent_docs/decisions.md. If none, write: "None".>
```

If a decisive fact cannot be verified, it returns `Status: NEEDS_CONTEXT` with numbered research questions tagged `scout` / `analyst` (plus the partial plan path, if any); see [PLAN Research Loop](pipeline.md#plan-research-loop). If the conductor says no further research is possible, it writes the plan with `unverified` markers instead.

**Hard limits:**
- Do NOT implement code — only plan
- Do NOT create task YAML files (dispatcher's job)
- Do NOT skip trade-off analysis — always present options
- Do NOT use vague descriptions — exact file paths and line references required

---

## Dispatcher

**Role:** Breaks the approved plan into cohesive, parallelizable YAML task files.

**Model:** Haiku 5.5 (`claude-agent/haiku#high`)  
**Mode:** `subagent`

**Permission tier — Read-only + task write:**
- `edit`: **deny** except `*.tmp/tasks/*`
- `subagent`, `webfetch`, `websearch`: **deny**
- `shell`: deny except `mkdir *` and the read-only allowlist (`ls`, `grep/egrep/fgrep`, `cat`, `head`, `tail`, `wc`, `sort`, `uniq`, `awk`, `cut`, `tr`, `jq`, `column`, `nl`, `rev`, `tac`, `find` with the ask-on-exec/delete guard)

**What it does:**
1. Reads the approved plan document
2. Creates `.tmp/tasks/{feature}/` directory
3. Writes `tasks.yaml` (coordinator: feature metadata, dependency graph, batches, mutable status)
4. Writes `subtask_01.yaml` … `subtask_NN.yaml` (write-once, self-contained agent tasks; no status field)
5. Each subtask has a self-contained `goal`; optional `read:` list and a quoted `plan_ref: "<plan>#<step heading>"` (implementer reads the plan only if the goal is unclear)

**Each subtask must be:** cohesive (a module/file set), self-contained, testable, independent within its batch. Merge tasks that read mostly the same files; don't split just for parallelism (each task costs ~10k tokens of skill loading). Soft upper bound: split when a task would touch more than ~8 files, span more than one module/layer, or have more than ~6 acceptance criteria; cohesion still wins over parallelism.

**Skills it loads:** `task-schema` (always — defines the YAML schemas)

**Hard limits:**
- Do NOT implement any code
- Do NOT create tasks without acceptance criteria
- Do NOT create tasks whose `goal` depends on reading the plan file — the goal is self-contained; `plan_ref` is an optional backup, read only if the goal is unclear
- Do NOT create circular dependencies or put dependent tasks in the same parallel batch
- Do NOT add a status field to subtask files — status lives only in `tasks.yaml`

---

## Infra

**Role:** Infrastructure implementation specialist.

**Model:** Sonnet 5.5 (`claude-agent/sonnet#medium`)  
**Mode:** `subagent`

**Permission tier — Full implementer:** same as `coder` (no edit restriction; `subagent`/`webfetch`/`websearch` denied; shell via global rules)

**What it does:** IaC, CI/CD configs, container configs, cloud infrastructure.

**Expertise:** Docker (multi-stage, distroless), Kubernetes (Deployments, Services, Ingress, RBAC, CRDs), Helm (charts, templates, hooks), Terraform (modules, state, workspaces), GitHub Actions, AWS/GCP/Azure, Prometheus/Grafana, Vault/SOPS

**Validation step:** For each file type, runs: `docker build --check`, `helm lint`, `terraform validate && fmt -check`, `kubectl --dry-run=client`

**Skills it loads:** `impl-protocol` only (not `coding-standards` — IaC is not application source); also the code-host CI skill (e.g. GitHub Actions) if one is installed. Reports an Infra Checklist (Security, Idempotency, Conventions, Validation — each PASS/FIX).

**Hard limits:**
- Do NOT hardcode secrets — use secret references
- Do NOT use `latest` image tags — pin versions
- Do NOT omit resource requests/limits
- Do NOT create overly permissive RBAC rules
- Do NOT skip validation steps

---

## Coder

**Role:** General-purpose implementer for all application code (frontend, backend, scripts, config, docs). Replaces the former `frontend` and `backend` agents; only IaC/CI work goes to `infra`. Also serves as overflow capacity for parallel batches.

**Model:** Sonnet 5.5 (`claude-agent/sonnet#medium`)  
**Mode:** `subagent`

**Permission tier — Full implementer:** no edit restriction; `subagent`, `webfetch`, `websearch`: **deny**; shell follows the global rules (ask by default, read-only allowlist allowed, destructive commands ask); `.env`/`.http`/`.secrets` edits still denied globally; `ast-grep` `-U`/`--update-all` allowed (coder only), `-i`/`--interactive` ask

**What it does:** Any coding task — TypeScript, Python, Go, Java, Rust, C#, shell scripts, Makefiles, config files, DB migrations, markdown docs.

**Skills it loads:** `impl-protocol`, `tdd` (always, before starting); `impl-protocol` loads `coding-standards` for it when a changed file is application source (matching pack if `ai-stack` names one, else core only)

**Hard limits:** No skipping tests when required, no scope creep

---

## Documenter

**Role:** Detects new user-facing surface introduced by code changes and writes the documentation.

**Model:** Haiku 5.5 (`claude-agent/haiku#high`)  
**Mode:** `subagent`

**Permission tier — Bounded writer:**
- `edit`: no agent restriction (global file protection still applies)
- `shell`: deny except `git diff/log/show/status`, `ls`
- `subagent`, `webfetch`, `websearch`: **deny**

**What it detects:** Environment variables, configuration keys, events/Kafka topics, CLI flags, feature flags, exported functions/types, secret references (names only, not values). Also detects changes to agent definitions (`agents/*.md`), skill definitions (`skills/*/SKILL.md`), and pipeline/orchestration rules — evaluates whether `agent_docs/` needs updating using the "wrong decision" test.

**Does NOT document:** Internal-only symbols, private functions, API endpoints (covered by OpenAPI/Swagger).

**Where it writes:** Checks in priority order: `/docs` reference files → `README.md` sections → inline docs (JSDoc/GoDoc) → `CHANGELOG.md` → creates `docs/configuration.md` as last resort. Also updates `agent_docs/` when agent/skill changes would cause an agent reading those files to make an incorrect decision; may **create new files** inside the existing `agent_docs/` directory (e.g. `agent_docs/project-patterns.md`, `agent_docs/decisions.md`) when warranted by discovery findings passed from scout or architect.

**Lazy-loaded format file:** `skills/orchestration/DOCUMENTER-FORMAT.md`, read per section only when writing an entry template, an `agent_docs/` finding or the report (no skill load needed).

**Hard limits:**
- Do NOT document API endpoints
- Do NOT write implementation code
- Do NOT update pre-existing items that weren't changed in this diff
- Do NOT invent default values — derive from code or use "—"
- Do NOT write actual secret values — names and purposes only
- Do NOT create the `agent_docs/` directory itself if it doesn't exist — only write inside it when it already exists
- Do NOT update `agent_docs/` for minor wording tweaks — apply the "wrong decision" test first

---

## Reviewer

**Role:** Code review and security analysis. A thin caller of the `nitpick` skill: it maps the dispatch mode to a `Nitpick scope:` and follows the skill; checklists, severity, evidence gating, PROVE and the report format live in `nitpick`. Three dispatch modes.

**Model:** Sonnet 5.5, high variant (`claude-agent/sonnet#high`)  
**Mode:** `subagent`

**Permission tier — Read-only (scratch repros only):**
- `edit`: **deny**, except `.tmp/review-proof/` (scratch repros)
- `subagent`, `webfetch`, `websearch`: **deny**
- Repro runners (`node`, `python3`, `pytest`, `bash`, `sh`, `go run`, `java`, `npx vitest run`, `npx tsx` on `.tmp/review-proof/*`): **ask**, each followed by a per-runner `*..*` deny (last match wins; no global `*..*` deny, it would break `git diff a..b`); `rm -rf .tmp/review-proof/*` is also **ask** (prefix patterns cannot exclude extra arguments), `rm -rf *..*` denied. A spike showed `ask` prompts from a background subagent reach the user
- `shell`: deny except `git diff/log/show/status`, `git check-ignore`, `ls`, `npm/npx audit-ci/yarn/pnpm/bun audit`, `trivy`, `grype`, `syft`, `go list -m all`, `pip audit`, `safety check`, `gh pr view/diff`, `mkdir -p /tmp/review-*` / `rm -rf /tmp/review-*` (the latter confined by a trailing-argument deny `rm -rf /tmp/review-* ?*`; relies on `?` matching one character, unverified), and generic read helpers (`grep`, `cat`, `head`, `tail`, `wc`, `sort`, `uniq`, `awk`, `cut`, `tr`, `jq`, `column`, `nl`, `rev`, `tac`); `ast-grep run|scan` allowed (search only; the write flags `-U`/`--update-all`/`-i`/`--interactive` ask); `git *--output*` denied; shell reads of protected files (`.env*`, `*.secrets`, `*.http`, …) denied; no PR comment/approve commands

**Dispatch modes:**

| Mode | Triggered by | Nitpick scope | What runs |
|------|-------------|---------------|-----------|
| `review` | Standalone review (local or PR), incl. on request after Tier 2 | `standard` | Passes 1–3, Pass 4, PROVE |
| `security` | Standalone security scan | `§4, security, pass-4, prove` | Security scan; reports a `Security:` PASS/FAIL line only, no code verdict |
| `full` | Tier 3 REVIEW+SECURE combined pass | `standard, security` | Code review + security scan; code verdict and Security line |

**Pipeline reviews:** the conductor passes `base_commit`; the reviewer reviews `git diff <base_commit>` plus untracked files from `git status --porcelain --untracked-files=all`.

**PR proving phase 2:** dispatched with `snapshot:`, `head_sha` and a candidate list, it runs only PROVE for those candidates against the snapshot (`.tmp/review-pr-<N>/`, downloaded and later deleted by the main session, never by the reviewer) and returns a PROVE addendum with the recomputed verdict for the original scope. A snapshot is not a sandbox.

**Code review lenses:** Spec compliance, correctness, architecture adherence, test coverage, code quality (incl. simplification — guard clauses, standard-library use, dead code, unnecessary abstractions), maintainability, edge cases & performance

**Security scan sections:** Secrets detection, injection vulnerabilities (SQLi/XSS/RCE/path traversal), auth & authz, data exposure, dependency audit, infrastructure security

**Severity classification:**

One scale (`nitpick`). Security findings map onto it:

| Security (old) | Severity |
|----------------|----------|
| Critical | Critical (needs PROVEN; unproven → Important) |
| High, Medium | Important |
| Low | Suggestion |

**PR review:** If given a PR URL (any host), loads `pr-review` skill (chains `nitpick` internally) plus the host skill if one is installed (must be loaded before running that host's CLI; its data-handling rules apply). GitHub PRs work with `gh` without an extra skill. PR review is read-only — findings are reported to the user, never posted to the PR. If no URL, loads `nitpick` directly.

**Hard limits:**
- Do NOT modify any files outside `.tmp/review-proof/`
- Do NOT download PR code or delete `.tmp/review-pr-*`
- Do NOT suggest style changes as Critical
- Do NOT block on personal preference
- Do NOT rubber-stamp — flag issues honestly

---

## Deployer

**Role:** Build verification and DevOps operations. Final gate before merge/deploy.

**Model:** Haiku 5.5 (`claude-agent/haiku#high`)  
**Mode:** `subagent`

**Permission tier — DevOps with caution:**
- `edit`: no agent restriction (global file protection still applies)
- `shell`: global rules; destructive/deploy actions (`terraform apply`, `kubectl apply`, `rm`, `sudo`, …) are `ask` globally, production deploys still require explicit user approval
- `subagent`, `websearch`: **deny**; `webfetch`: no agent rule (not denied)

**What it does:**

As pipeline Stage 7 (DELIVER): runs build, tests, lint, type check, integration tests; produces Build Verification Report with PASS/FAIL per check.

As standalone DevOps: modifies Helm charts, Dockerfiles, CI configs (with approval); debugs build failures; sets up new CI/CD pipelines; manages deployment workflows.

**Skills it loads:** code-host CI skill (e.g. GitHub Actions) if one is installed; `dev-workflow` (branch/release conventions; project conventions win)

**Hard limits:**
- Do NOT deploy to production without explicit user approval
- Do NOT run `terraform apply` or `kubectl apply` without approval
- Do NOT modify secrets or credentials directly
- Do NOT skip build verification steps
