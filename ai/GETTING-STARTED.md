# Getting started

Using the setup: install, verify, extend locally. Reference: [README](README.md), [Extending](README.md#extending). Changing this repo: [CONTRIBUTION.md](CONTRIBUTION.md).

## 1. Tools
Keep the clone in place: installed entries are symlinks into it.

| Tool | Need | macOS (brew) | Ubuntu 24.04 (apt) |
|---|---|---|---|
| bash 3.2+, git | required | `brew install git` (stock `/bin/bash` works) | `sudo apt install git` |
| `jq` | required (without it the Claude file-protection hook blocks every call) | `brew install jq` | `sudo apt install jq` |
| `python3` 3.9+ | required for the Claude agents generator, `ai-pipeline tasks-lint`, `claude-usage`, `lint-ai.py`; other `ai-*` helpers don't need it | `brew install python` | `sudo apt install python3` |
| `shellcheck` | optional | `brew install shellcheck` | `sudo apt install shellcheck` |
| `herdr`, `gh`, `ast-grep` | optional | see their projects | see their projects |

Harness: OpenCode 2.x with the `claude-agent` provider, and/or Claude Code.

## 2. Install
```bash
ai/install-opencode.sh      # OpenCode: agents, skills, rules, config -> ~/.config/opencode
ai/install-claude-code.sh   # Claude Code: settings, hooks, skills, themes -> ~/.claude
```
- Agents: OpenCode gets links; Claude Code gets files generated into `~/.claude/agents/` (marker `GENERATED`, never hand-edit).
- Conductor: OpenCode starts it by default; in Claude Code start it with `claude --agent conductor`.
- Skills: one link per skill dir in both harnesses. Global review rules are not linked by the installers (see below).
- Re-run after a pull or after adding an agent, skill or rule. Idempotent.
- `--check` reports what would change and writes nothing.
- A real file or a foreign symlink at a target is a conflict: left untouched, listed at the end, exit 1 (other links are still made). Nothing is overwritten.
- Dangling links into the repo are pruned.
- `~/.claude/settings.json` is linked live. If it is a real file the installer prints the diff and stops; `--replace-settings` backs it up (`settings.json.bak-<ts>`) and links.
- `jdtls`, `typescript-language-server`, `claude-usage`, `zoom-update` (Linux/deb only) and the `ai-*` helpers land in `~/.local/bin`. Put it first on `PATH`.
- herdr files (`~/.claude/hooks/herdr-agent-state.sh`, its OpenCode plugins) belong to herdr; its reinstall may revert the fail-soft hook (`ai-doctor` WARNs).

## 3. Verify
`ai/bin/ai-doctor [--harness claude|opencode|both]` prints one `OK|WARN|FAIL|SKIP` line per check (tools, links, hooks, settings, `PATH`); exit 1 on FAIL. Run it after every install.

## 4. Extend locally
Nothing below edits this repo.
- **Add a skill:** create `<id>/SKILL.md` (frontmatter `name`, `description`) in `~/.config/opencode/skills/` or `~/.claude/skills/` (personal), or `.opencode/skills/`, `.claude/skills/`, `.agents/skills/` in a project. The directory name is the ID; the installers leave it alone.
- **Replace a skill:** use the same ID; project level beats global. At a path the installer links, yours is reported as a conflict and kept.
- **Add an agent (OpenCode):** drop `<id>.md` into `~/.config/opencode/agents/`.
- **Project conventions:** the project's `AGENTS.md`; `nitpick` and `coding-standards` defer to it.
- **Project review rules:** `REVIEW.md` in the project root (`P…` IDs, read from the base branch in PR reviews). Format: [review-rules.example.md](skills/nitpick/references/review-rules.example.md). Rules never disable evidence gating or read-only rules.
- **Personal review rules:** global rules (`G…`) live outside this repo. Symlink `~/.config/ai/review-rules.md` to your rules file manually; `nitpick` Pass 4 reads it (single slot). `ai-doctor` WARNs when it is missing.
- **Integrations and MCP:** company skills and MCP servers live in a separate private repo: [Extending](README.md#extending).
