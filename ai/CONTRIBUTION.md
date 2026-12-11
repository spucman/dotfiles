# Contributing

Changing and checking this repo (skills, agents, helpers). Using it: [GETTING-STARTED.md](GETTING-STARTED.md). Rules live in [AGENTS.md](AGENTS.md) and [README.md](README.md); this file only links them.

## 1. Layout
| Path | Holds |
|---|---|
| `ai/agents/` | one `<id>.md` per agent (OpenCode V2 frontmatter + prompt body) |
| `ai/skills/<id>/` | `SKILL.md` + optional `references/`, `scripts/`, `assets/` |
| `ai/bin/` | `ai-*` helper commands, linked to `~/.local/bin` |
| `ai/lib/` | installer helpers (`portable.sh`, `install-common.sh`, `jsonc.sh`), `gen-claude-agents.sh` + `gen_claude_agents.py`, `lint-ai.py`, `upstream-skills.txt` |
| `ai/tests/{bin,lib,hooks}`, `tests/scripts/` | self-tests, shared `ai/tests/lib.sh` |
| `ai/evals/<skill>/` | eval corpora (`nitpick`: scenarios, `static-checks.sh`, `test-static.sh`, `run-gate.sh`, [README](evals/nitpick/README.md); `pr-review`: `evals.json`) |
| `ai/rules/` | always-on rules |
| `config/opencode/`, `config/claude/` | OpenCode config; Claude `settings.json`, hooks, themes |
| `scripts/` | commands linked to `~/.local/bin` (`jdtls`, `claude-usage`, ...) |
| `agent_docs/` | deep dives, [decisions](../agent_docs/decisions.md), glossary |

## 2. Skills
- Edit `ai/skills/<id>/SKILL.md`; the directory name is the ID. Layout and prose rules: [AGENTS.md](AGENTS.md#skill-directory-layout), [Skill & Agent Prose](AGENTS.md#skill--agent-prose).
- A skill dir holds at most 10 files besides `SKILL.md`; `references/` files are linked from `SKILL.md` with a when-to-read clause. Do not name a skill after a Claude Code built-in.
- Eval corpora go in `ai/evals/<skill>/`, never in the skill dir. Copied upstream skills stay unchanged and are listed in `ai/lib/upstream-skills.txt`.
- Run `python3 ai/lib/lint-ai.py`: frontmatter, links, description caps, doc counts, `cs-*` (coding-standards file count, links, unique IDs, router table = `ai-stack --table`).
- `coding-standards`: stack-neutral core in `SKILL.md`, packs in `references/stack-<id>.md` (IDs `<id>-cs-<n>`), project override template `references/project-override.example.md`. `nitpick` shares only rule IDs with it, no files.
- `nitpick` rules: one line `Flag X when Y — <severity>, because Z`; only PROVEN findings can be Critical. Add a seeded bug and a decoy under `ai/evals/nitpick/scenarios/<id>/` and `truth.md`, run `static-checks.sh`, then the evals (section 6). New stack pack: `references/stack-<id>.md`, IDs `<id>-<n>`, one router row ([rules](AGENTS.md#skill--agent-prose)).
- Skill count changes: update the counts in `ai/AGENTS.md` and `ai/README.md` (`lint-ai.py` checks them).

## 3. Agents
- Edit `ai/agents/<id>.md` (kebab-case filename = ID). Frontmatter: `description` (folded `>` block), `mode`, `model` (`claude-agent/(opus|sonnet|haiku)`, optional `#low|medium|high|xhigh|max`), `permissions`. Schema, tiers and shell-scanner rules: [AGENTS.md](AGENTS.md#agent-frontmatter-schema), [Permission Tiers](AGENTS.md#permission-tiers).
- Every `permissions` entry is ONE line: `  - { action: X, resource: "Y", effect: Z }`; last matching rule wins.
- End a new agent with the shared tail: everything from the first `.env` deny row on (`.env`, `.secrets`, `.http`, `Local*Config*.kt` denies) is copied from an existing agent; `lint-ai.py` requires it identical and last in every agent. Keep the `find` and `ast-grep` blocks identical (`coder` is exempt for `ast-grep`).
- Protected names: `PROTECTED-NAMES` in `config/claude/hooks/file-protection.sh` is the parity source; `lint-ai.py` compares it with `opencode.jsonc` and the agent files.
- Claude Code: `bash ai/lib/gen-claude-agents.sh ai/agents <dir>` renders the agents; `--check ai/agents <dir>` is the sync lint. Mapping: deny rules -> `disallowedTools`, `edit` allows -> `agent-write-guard.sh '<glob>'` hook (`onFailure: block`), `#variant` -> `effort` (unknown: error). The guard covers Edit/Write/NotebookEdit/MultiEdit only; Bash is not restricted per agent there (`settings.json` applies), so read-only agents are tool-level read-only (the generator refuses guarded agents without an executable guard). Never hand-edit generated files.
- Update the model table in `ai/AGENTS.md` and the agent section in `ai/README.md`; `agent_docs/agent-catalog.md` if the routing changes.

## 4. Helpers and scripts
- Bash 3.2 (stock macOS) and bash 5 on Linux: no `mapfile`, associative arrays, `${x,,}` or GNU-only flags. Source `ai/lib/portable.sh` for `resolve_path` and friends instead of `readlink -f`.
- Python: `python3` 3.9+, stdlib only, run with `-I`. JSON: `jq`. No ruby; perl only in `lib-validity.sh`.
- A helper in `ai/bin/` has a usage/`--help`, a stable `OK|FAIL ...` output and exit codes (0 ok, 1 findings, 2 usage). Skills that call it keep a fallback sentence. List it in [AGENTS.md](AGENTS.md#install-script) and the README "Dev tooling" table.
- Installers: `ai/lib/install-common.sh` (`link_file`, `link_category`, `link_rules`, `link_bin`); behavior in [Install Script](AGENTS.md#install-script).

## 5. Tests
- One test per tool, named like the source: `ai/tests/{bin,hooks}/` (`../lib.sh`), `ai/tests/lib/<area>/` (`../../lib.sh`), `tests/scripts/` for `scripts/*` (`../../ai/tests/lib.sh`). `source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/<path>"` sets `REPO_ROOT`, `AI_DIR`, `TESTS_DIR` cwd-independent.
- Sandbox everything: `mktemp -d` for repos and a fresh `HOME`; the real `~` and checkout are never written. Print `PASS|FAIL <case>`, exit 1 on any FAIL, clean up in a `trap`.
- Write the failing case first. Tests run under `bash` and `/bin/bash` (3.2) from `ai/check.sh`; pure jq/python tests (`jsonc`, `lint-ai`) run once. `check.sh` globs `ai/tests/{bin,lib/*,hooks}` and `tests/*`.

## 6. Checks
| Command | Runs |
|---|---|
| `ai/check.sh [--quick] [--strict] [-j N]` | lint, static checks, `bash -n` (both shells), shellcheck, py-compile, JSON parse, self-tests, generator render. `-j N` parallel steps (default 4); `--quick`: PATH bash only, skips `test-static.sh` (~40 s vs ~2 min); `--strict`: a SKIP of python3/jq/shellcheck becomes FAIL. Env `TEST_STATIC_JOBS` |
| `python3 ai/lib/lint-ai.py [--strict]` | agents, skills, relative links in `ai/**/*.md`, doc counts and model tables, protected-name parity, generator. `OK|WARN|FAIL|SKIP` lines; `--strict` makes WARN fail |
| `bash ai/evals/nitpick/static-checks.sh` | budgets, links, greps, syntax, corpus hygiene, doc caps (no model) |
| `bash ai/evals/nitpick/test-static.sh` | mutates scratch copies and expects each check to flip to FAIL (~3 min) |
| `ai/bin/ai-doctor` | the installed setup, not the repo |

Run `static-checks.sh` first after editing `ai/skills/nitpick/`. Evals: [evals README](evals/nitpick/README.md). Full gate: fires in ≥2 of 3 runs, quiet 3 of 3, then the A/B token gate. **Reduced gate** (Q4, wording changes): `bash ai/evals/nitpick/run-gate.sh <scenario…>` runs arm B, 1 repeat, both tools. Pass: the fire scenario fires, no new unmatched Important/Critical, decoys stay quiet, token ratio ≤1.15. `check.sh` never runs it (costs tokens); run it by hand; on failure roll back, no re-wording loop. Dry runs: `--dry-run`; env `NITPICK_SCENARIOS_DIR`, `NITPICK_AB_DIR`, `NITPICK_RUN_ROOT`. OpenCode has no `--variant` flag: put it in the model string (`claude-agent/sonnet#high`). Field checks F-1 to F-3 stay in [decisions](../agent_docs/decisions.md).

## 7. Budgets
All caps sit in the `CONFIG` block of `ai/evals/nitpick/static-checks.sh`; change one there only, and keep `test-static.sh` and the quoting docs in step (`docs:*` checks every `≤N lines|KB|B` in `AGENTS.md`, `decisions.md` and this file against the config).
- `nitpick/SKILL.md` ≤175 lines / ≤10 KB; nitpick pack ≤55 lines / ≤3.2 KB; coding-standards pack ≤80 lines / ≤4.5 KB; load sums and pass files in bytes (config).
- `ai/AGENTS.md` ≤101 lines; `ai/GETTING-STARTED.md` ≤80 lines / ≤5.5 KB; this file ≤76 lines / ≤8.8 KB.
- Reviewer body ≤36 lines.
- `lint-ai.py`: description caps (skill 300, agent 350 chars; FAIL).
A cap raise is a user decision recorded in `agent_docs/decisions.md`.

## 8. Commits, branches, review
- Branch `feature|bugfix/<KEY-123|123>-<3-6 words>`; Conventional Commits. Rules: `dev-workflow` skill. Validate: `ai-commit-check "<msg>" [branch]`.
- Run `ai/check.sh` (full) before committing; fix every FAIL. Commit docs with the code they describe.
- Record design decisions in `agent_docs/decisions.md` (`## Title — date`, Decision / Reason / Rejected alternatives); use the `domain-modeling` skill for `GLOSSARY.md` terms and ADRs.
- Before merging: review the branch with `nitpick` (`reviewer` agent or `pr-review` for a PR URL); fix Critical and Important findings.
