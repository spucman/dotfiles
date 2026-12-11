#!/usr/bin/env bash
# Generates Claude Code subagent files from the OpenCode agent files in ai/agents.
# Usage: gen-claude-agents.sh [--check] <src_dir> <dst_dir>
# Thin wrapper (bash 3.2); the logic lives in gen_claude_agents.py (python3 stdlib only).
set -uo pipefail

dir="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

if ! command -v python3 >/dev/null 2>&1; then
  echo "gen-claude-agents: python3 is required but not installed" >&2
  exit 1
fi
exec python3 -I "$dir/gen_claude_agents.py" "$@"
