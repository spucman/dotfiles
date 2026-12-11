# ai/ — Multi-Agent AI Coding System (OpenCode 2.x)

Conductor–subagent pipeline (7 stages) with 10 agents and 15 skills, deployed via symlink installer.

## WHERE TO LOOK

| Task | Location | Notes |
|------|----------|-------|
| Add/edit agent | `agents/{name}.md` | V2 YAML frontmatter + markdown body; kebab-case filename = agent ID |
| Add/edit skill | `skills/{name}/SKILL.md` | Dir may also contain `scripts/`, `references/`, `assets/`; eval corpora go in `evals/<skill>/` (see Skill & Agent Prose) |
| Add/edit rule | `rules/{name}.md` | Plain markdown; active every session via `instructions` |
| Global permissions, MCP, default model/agent | `../config/opencode/opencode.jsonc` | Shell allow/ask rules, file protection |
| Terminal client settings | `../config/opencode/cli.json` | Theme, diffs |
| Use / change this repo | `GETTING-STARTED.md` / `CONTRIBUTION.md` | Install, verify, local extension / skills, agents, helpers, tests, checks, budgets |
| Claude agents, helper commands | `lib/gen-claude-agents.sh`, `bin/ai-*` | Generator (see Install Script); helpers are listed there |
| Install | `install-opencode.sh` | `ln -sfn` agents/, skills/ entries, rules/ files, config files → `~/.config/opencode/` |
| Pipeline reference | `README.md` | Agent matrix, skill catalog, routing rules (Mermaid diagrams) |
| Full agent + skill reference | `../agent_docs/` | Deep dives — pipeline, agent catalog, skill catalog |

## CONVENTIONS

### Agent Frontmatter Schema
```yaml
description: >       # Multi-line, used for intent routing and shown to the model choosing a subagent
mode: primary|subagent
model: claude-agent/sonnet#medium   # provider/model#variant (low|medium|high|xhigh|max)
permissions:         # ordered rules, LAST MATCHING RULE WINS; appended after global rules in opencode.jsonc
  - { action: edit, resource: "*", effect: deny }
  - { action: edit, resource: "*.tmp/reports/*", effect: allow }
```
Do **not** use V1 fields (`tools`, `permission`, `permissionMode`, `hooks`, `effort`, `temperature`, `name`) — V2 ignores them with a warning. The Markdown body is the agent's system prompt. Every `permissions` entry is ONE line, `  - { action: X, resource: "Y", effect: Z }` (`lint-ai.py` enforces it; the generator parses only that form).

Actions: `edit` (edit/write/patch), `shell`, `subagent`, `read`, `webfetch`, `websearch`, `skill`, `<server>_<tool>` (MCP tools). Effects: `allow`, `ask`, `deny`. Without a matching rule the default is allow (`*` base policy), so read-only agents deny first and allow exceptions after.

### Model Assignment (`claude-agent/opus|sonnet|haiku` = aliases, now Opus/Sonnet/Haiku 5.5; no pinned IDs)
| Model | Agents | Rationale |
|-------|--------|-----------|
| `claude-agent/opus#medium` | architect | Deep planning |
| `claude-agent/sonnet#high` | reviewer | Thorough review |
| `claude-agent/sonnet#medium` | conductor, analyst, coder, infra | Orchestration, research, implementation |
| `claude-agent/haiku#high` | scout, dispatcher, deployer, documenter | Search, task YAML, git/PR mechanics, doc updates |

### Permission Tiers
- **Read-only** (scout, analyst, reviewer): `edit` denied; scout/analyst may write `.tmp/reports/` only; reviewer may write `.tmp/review-proof/` only; `shell` denied except a read-only allowlist; the reviewer's repro runners (`node`, `python3`, `pytest`, `bash`, … on `.tmp/review-proof/*`) are `ask`, followed by per-runner `*..*` denies (a spike showed `ask` prompts from a background subagent reach the user)
- **Planners** (architect, dispatcher): `edit` limited to `.tmp/plan/` / `.tmp/tasks/`; architect: scout's shell allowlist minus `sort`, `uniq`, `file`, `git branch`, `git show` and unrestricted `git diff` (only `--stat|--name-only`), plus `rm`/`mv` on `.tmp/plan/*` with `ask` (prefix pattern: extra path arguments are not excluded); dispatcher: a read-only list without `git`, `file`, `diff`, `stat`, `du`, `ast-grep`, plus `awk`, `mkdir`, `ai-stack`, `ai-pipeline`
- **Implementers** (coder, infra, deployer): `edit` allowed; `subagent` denied; shell falls back to the global rules (ask by default, destructive commands ask). **Documenter**: same, but shell is `*` deny with only `git diff|log|show|status` and `ls` allowed (no global fallback)
- **Claude Code**: subagents have no `permissions:` field. The generator maps deny rules to `disallowedTools`; a read-only/planner agent with `edit` allows gets a frontmatter PreToolUse hook (`config/claude/hooks/agent-write-guard.sh '<glob>'`, `onFailure: block`, same raw globs as the `edit` allows, `..` and symlink escapes blocked) that covers Edit/Write/NotebookEdit/MultiEdit only. **Bash is not restricted per agent** (`config/claude/settings.json` allow/ask applies), so there read-only agents are only tool-level read-only: a shell redirect can still write. The generator refuses guarded agents without an executable `~/.claude/hooks/agent-write-guard.sh`; `ai-doctor` FAILs on it
- **Conductor**: `edit` denied except `.tmp/show-me/*` and exactly two state paths, `.tmp/pipeline-state.yaml` and `.tmp/tasks/*/tasks.yaml`; the only agent that may use `subagent`

### Skill Directory Layout
`SKILL.md` (required) + optional `scripts/`, `references/`, `assets/` subdirs (eval corpora live in `ai/evals/<skill>/`). The directory name is the skill ID. `references/` files are lazy-read: `SKILL.md` links them and the agent reads one only when it reaches that step (e.g. `nitpick/references/pass-N-….md`). Don't name skills after Claude Code built-ins: a personal skill replaces the built-in (e.g. a `code-review` skill replaces `/code-review ultra`; the review skill is `nitpick`). Skills may also carry sibling `*-FORMAT.md` template files linked from `SKILL.md` (e.g. `domain-modeling/ADR-FORMAT.md`, `orchestration/SCOUT-PROMPT-FORMAT.md`); `orchestration/PR-PROVING-FORMAT.md` (conductor) and `DOCUMENTER-FORMAT.md` (documenter) are read on demand only.

> **Integration skills** (PR host, issue tracker, knowledge base, release workflow) are not in this repo. Agents reference them by role ("if a skill for X is installed, load it"), never by name. Company/project specifics belong in a separate repo — see README "Extending". A skill with the same ID installed later replaces the generic one.

> **Review rules** (read by `nitpick` Pass 4): global `~/.config/ai/review-rules.md` (a single slot; lives outside this repo, symlinked manually, not linked by the installers) plus the project's `REVIEW.md`. Never put rules inside a skill dir (overlays replace the whole dir) or in `~/.config/opencode/rules/` (auto-loaded every session).

### Skill & Agent Prose
0. **Scope:** skills here are tailored to their primary user; portability to other users or stacks is a non-goal, and taste rules stay in the skill.
1. Write calm imperatives with the reason in one clause; MUST/NEVER/caps only for safety gates.
2. Say what to do. Every prohibition names its alternative or exception; "never" only when absolute.
3. State scope explicitly ("every changed file", "all passes in scope").
4. A checklist item names its trigger and default severity: no bare nouns, no negated checkboxes.
5. Review prompts: coverage at the finding stage, one concrete threshold sentence to filter; never "be conservative / only important / don't nitpick".
6. Ask for artifacts, not written-out reasoning.
7. Stack-specific checks go to `references/stack-<id>.md`, read on detection; passes stay stack-neutral. Taste rules go to the pass or pack they belong to; a rule wanted for one stack only (e.g. `jvm-9`, file size) goes in that stack's pack.
8. File references: relative link plus a when-to-read clause, one level deep, no tool variables, one resolution sentence per `SKILL.md`; ≤10 files per skill dir besides `SKILL.md` (OpenCode lists a sample of 10).
9. Instructions that must survive compaction go at the top of `SKILL.md` (Claude Code re-attaches only its first ~5k tokens); cap `nitpick/SKILL.md` (checked by `static-checks.sh`) at ≤175 lines / ≤10 KB; copied upstream skills are kept unchanged.
10. Every new or reworded rule needs a seeded fire case and a decoy, run before commit; a decoy must never draw an Important or Critical finding.

- **Stack packs (nitpick):** `references/stack-<id>.md`, `<id>` one of `jvm|node|python|go|rust|dotnet`; rule IDs `<id>-<n>`, stable, never renumbered; one router row in `SKILL.md`; ≤55 lines / ≤3.2 KB per nitpick pack (coding-standards packs: ≤80 lines / ≤4.5 KB, `lint-ai.py`); a fire scenario plus a decoy repo of another stack; re-check the file count.
- **Evals:** corpora with fixtures, `truth.md` and runners live in `ai/evals/<skill>/`, never in the skill dir, so skill listings don't expose ground truth; the reduced gate `run-gate.sh` is in [CONTRIBUTION.md](CONTRIBUTION.md#6-checks).
- **coding-standards:** `SKILL.md` is a stack-neutral core, `references/stack-<id>.md` the packs (read via `ai-stack`); the project's `CODING-STANDARDS.md` overrides both; `nitpick` shares only rule IDs. **nitpick PROVE:** `prove-core.md` always, `prove-exec.md` only with a Critical candidate.
- **Hook test:** `bash ai/tests/hooks/test-file-protection.sh` (needs `jq`; `bash` and `/bin/bash`). The hook matcher is `Read|Edit|Write|Grep|Glob|Bash|NotebookEdit|MultiEdit`.

### Permissions & Shell Scanner
- OpenCode's shell scanner splits compound commands (`&&`, `||`, `;`, `|`, …); every extracted subcommand must match a rule. A pattern ending in ` *` also matches the bare command, so read-only agents allow the harmless pipe targets (`grep`, `head`, `wc`, `jq`, …) explicitly.
- An agent rule overrides a global `ask` when it matches last: scout's former `git branch *` allow ran `git branch -D x` without asking, so scout allows only exact `git branch` forms (bare, `-a`, `-r`, `-vv`, `-avv`, `--show-current`) plus `--list *` and `--contains *`; extra flags fall to the shell deny.
- `find` is allowed, but `-delete`, `-exec`, `-ok`, `-fprint*`, `-fls` variants re-ask.
- `ast-grep run|scan` is allowed globally and in scout, analyst, architect and reviewer; `-U`/`--update-all`/`-i`/`--interactive` ask there; coder allows `-U`/`--update-all` (user decision) and asks for `-i`/`--interactive` (it waits for input and can hang the agent shell).
- Allowlists and the protected-file denies are duplicated across agent files and must be kept in sync. Shell allowlists are a prefix-pattern mitigation against accidental writes, NOT a hard boundary: `git *--output*` is denied in scout, analyst, architect and reviewer, and `awk` remains in analyst/dispatcher/reviewer (scout has no `awk`); `sort` is allowed only bare or with one of `-u|-n|-r|-nr|-rn` and no arguments (stdin only: `-o`, `--output`, `--compress-program` cannot be passed); `uniq` likewise only bare or with one of `-c|-d|-u|-i` (no output-file operand). The architect additionally lacks `awk`, `sort`, `uniq`, `file`, `git branch`, `git show` and unrestricted `git diff` relative to scout. A hard boundary would need a scanner that understands flags (tracked separately).
- Shell matching is raw-text wildcard (`*` matches `/` and `..`): add a later per-prefix `*..*` deny (e.g. `node *..*`), never a global one (it breaks `git diff a..b`). Last matching rule wins.
- The reviewer's `rm -rf /tmp/review-*` allow is confined by a trailing-argument deny (`rm -rf /tmp/review-* ?*`); it relies on `?` matching one character (UNVERIFIED, check in the runtime verification) and is still a prefix-pattern mitigation, not a hard boundary.
- File protection (`.env*`, `*.http`, `*.secrets`) lives in the global rules in `opencode.jsonc`; do not add broad `read` allows in agent files, they would override it. Shell reads of these names are denied by raw-text patterns, globally and as the last rules of every agent file (copy them into a new agent). Globs cannot tell a search pattern from a file argument: a bare `.env` pattern is denied too, `process.env` passes; known gaps: `prod.env`, shell globs (`cat .e*`), variables and directory searches (`grep -r KEY .`) are not detected, and `.env.example` is denied in shell. `Local*Config*.kt` is denied in both harnesses; the `PROTECTED-NAMES` comment in `file-protection.sh` is the parity source (`lint-ai.py` compares it), and the Claude hook matches case-insensitively where the shell patterns do not. Further gaps (probed 2026-11-28): `cat <.env` (stdin redirect without a space) and `cat .ENV` (case-sensitive patterns; reads `.env` on a case-insensitive filesystem) are not denied.

### Install Script
- Both installers share `ai/lib/install-common.sh` (`link_file()`, `link_category()`, `link_rules()`, `link_bin()`): missing links are created and symlinks into the repo are relinked (`ln -sfn`)
- Real files and symlinks pointing outside the repo are conflicts: they are left untouched, listed at the end, and the installer exits 1 (other links are still made); `--check` is read-only; `prune_stale_links` removes dangling links into the repo
- herdr files are EXTERNAL (`~/.claude/hooks/herdr-agent-state.sh`, the `./herdr-opencode` plugin in `config/opencode/cli.json`, the `tui.jsonc` plugin): installed and rewritten by herdr, never edited here. A herdr reinstall may revert the fail-soft `settings.json` command (ai-doctor WARNs); `cli.json` is JSON, so it cannot be conditional
- Re-run the installer after adding any agent, skill or rule (`~/.config/ai/review-rules.md` is user-managed: symlink it manually)
- `install-claude-code.sh` links `settings.json` (live; `--replace-settings` backs up a real file first), `CLAUDE.md`, `statusline-command.sh`, themes, all hook scripts (per file) and all skills (per dir) into `~/.claude/`; other real files are reported as conflicts. Agents are GENERATED (not linked) into `~/.claude/agents/` by `ai/lib/gen-claude-agents.sh` (needs python3): line 2 carries the `GENERATED` marker, a file without it is a conflict, stale generated files are pruned, `--check` is the sync lint; never hand-edit them
- Helper commands in `ai/bin`, linked to `~/.local/bin`: `ai-stack` (stack detection), `ai-changes` (changed-file manifest), `ai-review-check` (review report format), `ai-pipeline` (pipeline state/paths/tasks lint), `ai-fingerprint` (project facts), `ai-commit-check` (commit message/branch vs `dev-workflow`), `ai-doctor` (installed-setup check); skills that call one (`dev-workflow`, `orchestration`) keep a fallback sentence for when it is missing

## ANTI-PATTERNS

- **Never** drop `subagent` deny from implementation/read-only agents — only the conductor dispatches subagents
- **Never** allow `edit` for read-only agents beyond their `.tmp/…` output/scratch folder — violates the security boundary
- **Never** omit `description` — it's the routing signal for intent detection
- **Never** put generated JSON in `references/` without a `.gitignore` entry (see `.gitignore`)
- **Never** allow `webfetch` for implementation agents — only conductor/analyst/deployer get external access
- **Never** put an agent-level rule after a `read` allow that could re-enable `.env` access
