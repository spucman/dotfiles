---
name: init-deep
description: >
  Generates hierarchical AGENTS.md files across the project tree so agents get local
  context. Use when the user runs /init-deep or asks to "generate AGENTS.md files" or
  "initialize agent context files".
---

# init-deep

Generate hierarchical `AGENTS.md` files. Root first, then complexity-scored subdirectories in parallel.

## Usage

```
/init-deep                   # Update mode: add/update where warranted
/init-deep --create-new      # Read existing → remove all → regenerate from scratch
/init-deep --max-depth=2     # Limit directory depth (default: 3)
```

---

## Why This Matters

Without `AGENTS.md` files, every agent that opens a project must spend tokens re-exploring the structure. With a hierarchy in place:

- The **conductor** reads the root `AGENTS.md` to route requests faster
- **Scout** treats the closest `AGENTS.md` / `agent_docs` as the baseline: it doesn't restate them, investigates only gaps for the request, and lists contradicted statements under "agent_docs candidates"
- **Implementers** (coder/infra) read the subdirectory `AGENTS.md` for local conventions
- Context stays lean — agents read only what is relevant to their current directory

---

## Workflow

### Phase 1 — Discovery (Parallel)

**Mark "Discovery" tasks as in_progress, then run concurrently:**

#### 1a. Bash Structural Analysis

```bash
find . -type d \
  -not -path '*/.*' \
  -not -path '*/node_modules/*' \
  -not -path '*/venv/*' \
  -not -path '*/dist/*' \
  -not -path '*/build/*' \
  -not -path '*/target/*' \
  | awk -F/ '{print NF-1}' | sort -n | uniq -c

find . -type f \
  -not -path '*/.*' \
  -not -path '*/node_modules/*' \
  -not -path '*/dist/*' \
  -not -path '*/build/*' \
  | sed 's|/[^/]*$||' | sort | uniq -c | sort -rn | head -30

find . -type f \( \
  -name "*.ts" -o -name "*.tsx" -o -name "*.js" \
  -o -name "*.py" -o -name "*.go" -o -name "*.java" \
  -o -name "*.rs" -o -name "*.kt" \
  \) -not -path '*/node_modules/*' \
  | sed 's|/[^/]*$||' | sort | uniq -c | sort -rn | head -20

find . -type f \( -name "AGENTS.md" -o -name "CLAUDE.md" \) \
  -not -path '*/node_modules/*' 2>/dev/null
```

#### 1b. Read Existing AGENTS.md Files

For each existing file found:
- `Read(filePath=...)` — extract key insights, conventions, anti-patterns
- Store as `EXISTING_AGENTS` map keyed by directory
- If `--create-new`: capture all content first, then delete all, then regenerate

Also check for an existing `agent_docs/` directory at the project root:
- If it exists, read each file to understand what deep topics are already documented
- Store as `EXISTING_AGENT_DOCS` map keyed by filename — avoid overwriting hand-edited content

#### 1c. Dispatch Scout Subagents

Use the `subagent` tool (`agent="scout"`) for parallel deep exploration. Scale based on project size:

| Project size | Scouts to dispatch |
|---|---|
| < 50 files | 2 |
| 50–200 files | 3–4 |
| 200–500 files | 4–5 |
| > 500 files | 1 per 100 files (max 8) |

Suggested scout prompts (fire in parallel):
```
subagent(agent="scout", description="Find entry points and architecture",
  prompt="Identify main entry points, overall architecture pattern (layered/hexagonal/monolith/monorepo), and primary data flow. Report the top-3 most-referenced files.")

subagent(agent="scout", description="Find project conventions",
  prompt="Find project-specific conventions: config files (.eslintrc, pyproject.toml, checkstyle.xml, etc.), naming patterns that deviate from language defaults, module boundaries, and any NEVER/ALWAYS comments in code.")

subagent(agent="scout", description="Find test patterns",
  prompt="Report test framework(s), test directory layout, any non-standard test conventions, and how integration tests differ from unit tests.")

subagent(agent="scout", description="Find anti-patterns",
  prompt="Search for comments containing 'DO NOT', 'NEVER', 'DEPRECATED', 'FIXME', 'HACK'. Report forbidden patterns and known technical debt hotspots.")
```

**Wait for all scouts to complete**, then merge findings with bash analysis and existing AGENTS.md content.

Mark both discovery tasks as **completed**.

---

### Phase 2 — Scoring & Location Decision

**Mark scoring task as in_progress.**

Score each candidate directory using this matrix:

| Factor | Weight | High threshold |
|---|---|---|
| File count | 3× | > 20 files |
| Subdirectory count | 2× | > 5 subdirs |
| Code file ratio | 2× | > 70% code files |
| Has module boundary | 2× | Has `index.ts`, `__init__.py`, `package.json`, `module-info.java` |
| Unique conventions found | 2× | Scout found project-specific rules |
| Has own config file | 1× | `.eslintrc`, `build.gradle`, `pyproject.toml` scoped here |
| Depth ≤ max-depth | gate | Skip if beyond `--max-depth` (default 3) |

**Decision rules:**

| Score | Action |
|---|---|
| Root (`.`) | Always create |
| > 15 | Create `AGENTS.md` |
| 8–15 | Create if the directory has a distinct domain |
| < 8 | Skip — parent `AGENTS.md` covers it |

Output a list:
```
AGENTS_LOCATIONS = [
  { path: ".", type: "root" },
  { path: "src/api", score: 17, reason: "high density + module boundary" },
  { path: "src/hooks", score: 12, reason: "distinct React hook domain" }
]
```

Mark scoring task as **completed**.

---

### Phase 2b — agent_docs Generation (when rich documentation sources exist)

**Trigger:** Run this phase when the project has rich documentation sources that are too large to inline in `AGENTS.md` but contain information that, if missing, would cause agents to make systematic mistakes.

#### Detection: Is agent_docs warranted?

Scan the project root for:
- A `README.md` exceeding ~200 lines with distinct topic sections
- A `/docs` directory with multiple reference files
- Large `.md` files (> 150 lines) that define system behaviour, protocols, or catalogs
- An existing `agent_docs/` directory (check `EXISTING_AGENT_DOCS` from Phase 1)

For each candidate source, apply the **"would removing this cause mistakes?" test:**

> If an agent reads only the AGENTS.md files and never sees this document, would it make systematic errors (wrong routing decisions, wrong permissions, wrong tool choices, broken workflows)?

If yes → this content belongs in `agent_docs/`. If no → it belongs in AGENTS.md or is skipped.

#### Identifying deep topics

Good candidates for `agent_docs/` files:
- **Pipeline / orchestration docs** — stage sequences, gate protocols, skip conditions, routing tiers
- **Agent catalogs** — per-agent models, permissions, skills loaded, hard limits
- **Skill catalogs** — per-skill triggers, key content, agent×skill matrix
- **Domain-specific references** — API contracts, event schemas, configuration reference

Not suitable for `agent_docs/` (put in AGENTS.md instead):
- Project structure overview
- Build and test commands
- Naming conventions
- Anti-patterns

#### Writing agent_docs files

For each identified deep topic:

1. **Check `EXISTING_AGENT_DOCS`** — if the topic file already exists and looks current, skip (or update only outdated sections)
2. **Identify source files** — which project files contain the authoritative content for this topic?
3. **Read source files** — read them directly; do NOT summarize from memory
4. **Write `agent_docs/{topic}.md`** — at the project root (not inside subdirectories)
   - Use descriptive kebab-case filenames: `pipeline.md`, `agent-catalog.md`, `skill-catalog.md`
   - Include a clear `# Title` and intro sentence
   - Organize with `##` sections matching the natural topic boundaries
   - Include tables, code blocks, and concrete examples from the source
   - Target 150–400 lines; split into multiple files if a topic exceeds ~400 lines

Create the directory if needed:
```bash
mkdir -p agent_docs
```

Mark this phase complete before moving to Phase 3.

---

### Phase 3 — Generate AGENTS.md Files

**Mark generation tasks as in_progress.**

#### File Writing Rule

- If `AGENTS.md` already exists at target path → use `Edit` tool
- If it does NOT exist → use `Write` tool
- Never use `Write` to overwrite an existing file

#### Root AGENTS.md Template

```markdown
# PROJECT KNOWLEDGE BASE

**Updated:** {DATE}
**Branch:** {BRANCH}  (from `git branch --show-current`)

## OVERVIEW
{1–2 sentences: what the project does + core stack}

## STRUCTURE
```
{root}/
├── {dir}/    # {non-obvious purpose only — skip obvious ones}
└── {entry point}
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| {task type} | {path} | {when non-obvious} |

## CONVENTIONS
{ONLY deviations from standard language/framework defaults}
{Empty section = use language defaults}

## ANTI-PATTERNS (THIS PROJECT)
{Patterns explicitly forbidden here — from scout findings + existing AGENTS.md}

## BUILD & TEST
```bash
{dev start / test / build commands — from package.json, Makefile, CI config, etc.}
```

## NOTES
{Gotchas, known issues, non-obvious dependencies}

## DEEP DIVES
{Include this section ONLY if agent_docs/ files were created in Phase 2b}
{If no agent_docs/ exist, omit this section entirely}

On-demand reference docs in `agent_docs/`. Load only when you need the detail.

| Topic | File | When to read |
|-------|------|-------------|
| {topic description} | `agent_docs/{filename}.md` | {when an agent should load it} |
```

**Quality gates for root:**
- 50–150 lines
- No generic advice (remove anything true of all {language} projects)
- No obvious information ("src/ contains source files")

#### Subdirectory AGENTS.md

For each scored location, dispatch a `coder` subagent:

```
subagent(agent="coder", description="Write AGENTS.md for {path}",
  prompt="""
  Write an AGENTS.md file for the directory: {path}
  
  Context from discovery:
  - Score: {score}, Reason: {reason}
  - Files in this dir: {file_list}
  - Scout findings for this area: {relevant_scout_output}
  - Parent AGENTS.md exists at: {parent_path} (do NOT repeat its content)
  
  Requirements:
  - 30–80 lines maximum
  - Never repeat information already in the parent AGENTS.md
  - Sections (only include sections with non-obvious content):
    OVERVIEW (1 line — what this directory owns)
    STRUCTURE (only if > 5 subdirs with non-obvious names)
    WHERE TO LOOK (most useful section)
    CONVENTIONS (only if different from root)
    ANTI-PATTERNS (only if there are dir-specific forbidden patterns)
  - Telegraphic style: cut every word that doesn't add information
  
  Write the file to: {path}/AGENTS.md
  """)
```

Dispatch all subdirectory writes in parallel (max 4 at a time, per orchestration rules).
Wait for all to complete.

Mark both generation tasks as **completed**.

---

### Phase 4 — Review & Deduplicate

**Mark review task as in_progress.**

For each generated file, verify:
- No generic advice copied from a template
- No content duplicated from parent `AGENTS.md`
- Within line limits (root: 50–150, subdirs: 30–80)
- Telegraphic style (no "this directory contains" type padding)

If a subdirectory `AGENTS.md` is almost entirely duplicating its parent, delete it — the parent covers it.

Mark review task as **completed**.

---

## Final Report

```
=== /init-deep Complete ===

Mode: {update | create-new}
Max depth: {N}

Files:
  [CREATED] ./AGENTS.md (root, {N} lines)
  [CREATED] ./src/api/AGENTS.md ({N} lines)
  [UPDATED] ./src/hooks/AGENTS.md ({N} lines)
  [SKIPPED] ./src/utils/ (score 5 — covered by parent)

Dirs analyzed:   {N}
AGENTS.md created: {N}
AGENTS.md updated: {N}
AGENTS.md deleted: {N}

Hierarchy:
  ./AGENTS.md
  ├── src/api/AGENTS.md
  └── src/hooks/AGENTS.md
```

---

## Anti-Patterns to Avoid

- **Over-documenting:** Not every directory needs an `AGENTS.md`. If the parent covers it, skip it.
- **Generic content:** Remove anything that is true of every TypeScript / Java / Go project.
- **Redundancy:** Child `AGENTS.md` must never repeat parent content.
- **Verbose style:** Telegraphic or cut it.
- **Sequential writes:** Use parallel `coder` dispatch for subdirectory generation.
- **Skipping existing content:** Always read existing `AGENTS.md` files before overwriting — they may contain hand-written gotchas.
