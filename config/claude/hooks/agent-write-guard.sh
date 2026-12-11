#!/usr/bin/env bash
# Per-agent write scope for read-only/planner agents (PreToolUse, matcher Edit|Write|NotebookEdit|MultiEdit).
# Usage: agent-write-guard.sh '<glob>' ['<glob>' ...]   (attached in an agent's frontmatter hooks)
# Allows a file write only when the path matches one of the globs; everything else exits 2.
#   path = .tool_input.file_path (Edit/Write/MultiEdit) or .tool_input.notebook_path (NotebookEdit)
#   Globs are raw-text `case` patterns (same as the OpenCode edit allows, e.g. '*.tmp/reports/*'),
#   matched against the path as given and against its absolute form ($PWD/<path> if relative).
#   A path with a `..` segment, a trailing `/` or a symlink as last component is always blocked (raw globs would let
#   .tmp/reports/../../x through); a symlinked parent must resolve to a path that still matches a glob.
#   No globs -> block everything. Fails closed on missing jq, unparseable JSON, empty tool name or
#   missing path; tools other than Edit/Write/NotebookEdit/MultiEdit exit 0 untouched.

if ! command -v jq >/dev/null 2>&1; then
  echo "Blocked: agent-write-guard requires jq, which is not installed" >&2
  exit 2
fi

set -f
input=$(cat)

if ! printf '%s' "$input" | jq -e . >/dev/null 2>&1 \
  || ! tool=$(printf '%s' "$input" | jq -r '.tool_name // empty') \
  || [[ -z "$tool" ]]; then
  echo "Blocked: agent-write-guard could not parse tool input" >&2
  exit 2
fi

case "$tool" in
  Edit|Write|MultiEdit) filter='.tool_input.file_path // empty' ;;
  NotebookEdit) filter='.tool_input.notebook_path // empty' ;;
  *) exit 0 ;;
esac

target=$(printf '%s' "$input" | jq -r "$filter")
globs="$*"

block() {
  echo "Blocked: $tool to \"$target\" is outside the allowed paths for this agent (${globs:-none})" >&2
  exit 2
}

[[ -z "$target" ]] && block

case "$target" in
  ..|../*|*/..|*/../*|*/) block ;;
esac

absolute="$target"
[[ "$target" != /* ]] && absolute="$PWD/$target"
[[ -L "$absolute" ]] && block

# resolved = absolute with the longest existing ancestor dir resolved through symlinks (cd -P)
existing=$(dirname "$absolute")
rest="${absolute#"$existing"}"
while [[ ! -d "$existing" && "$existing" != / ]]; do
  rest="/${existing##*/}$rest"
  existing=$(dirname "$existing")
done
resolved="$(cd -P "$existing" 2>/dev/null && pwd -P)${rest}" || block
[[ "$resolved" == //* ]] && resolved="${resolved#/}"

allowed=1
for glob in "$@"; do
  # shellcheck disable=SC2254 # the glob is an intentional pattern
  case "$target" in $glob) allowed=0 ;; esac
  # shellcheck disable=SC2254
  case "$absolute" in $glob) allowed=0 ;; esac
done
[[ $allowed -eq 0 ]] || block

[[ "$resolved" == "$absolute" ]] && exit 0
for glob in "$@"; do
  # shellcheck disable=SC2254
  case "$resolved" in $glob) exit 0 ;; esac
done
block
