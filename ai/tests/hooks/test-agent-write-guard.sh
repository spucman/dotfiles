#!/usr/bin/env bash
# Table test for hooks/agent-write-guard.sh.
# Usage: test-agent-write-guard.sh [hook-path]   (default: config/claude/hooks/agent-write-guard.sh)
# Each row feeds a tool call as JSON on stdin plus the allowed globs as arguments and compares
# the hook's exit code (allow = 0, block = 2). Prints "PASS|FAIL <n> <expected> <label>";
# exits 1 on any FAIL.

if ! command -v jq >/dev/null 2>&1; then
  echo "test requires jq" >&2
  exit 1
fi

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
hook="${1:-$REPO_ROOT/config/claude/hooks/agent-write-guard.sh}"
fails=0

SCOUT='*.tmp/reports/*'
CONDUCTOR_1='*.tmp/pipeline-state.yaml'
CONDUCTOR_2='*.tmp/tasks/*/tasks.yaml'
CONDUCTOR_3='*.tmp/show-me/*'

# check <n> <expected-exit> <label> <json> [glob...]
check() {
  local n="$1" expected="$2" label="$3" json="$4" actual
  shift 4
  printf '%s' "$json" | bash "$hook" "$@" >/dev/null 2>&1
  actual=$?
  if [[ "$actual" == "$expected" ]]; then
    echo "PASS $n $expected $label"
  else
    echo "FAIL $n $expected (got $actual) $label"
    fails=$((fails + 1))
  fi
}

# row <n> <expected-exit> <tool> <path> [glob...]
row() {
  local n="$1" expected="$2" tool="$3" path="$4" key=file_path
  shift 4
  [[ "$tool" == NotebookEdit ]] && key=notebook_path
  check "$n" "$expected" "$tool $path" \
    "$(jq -n --arg t "$tool" --arg k "$key" --arg p "$path" '{tool_name:$t,tool_input:{($k):$p}}')" "$@"
}

# Scout globs
row 1 0 Write '.tmp/reports/x.md' "$SCOUT"
row 2 0 Write '/abs/repo/.tmp/reports/x.md' "$SCOUT"
row 3 2 Write 'src/x.kt' "$SCOUT"
row 4 2 Edit '.tmp/reports/../../src/x' "$SCOUT"
row 5 0 NotebookEdit '.tmp/reports/n.ipynb' "$SCOUT"
row 6 2 NotebookEdit 'src/n.ipynb' "$SCOUT"
row 7 0 Edit '.tmp/reports/x.md' "$SCOUT"
row 8 2 Write '/abs/repo/.tmp/reports/../src/x' "$SCOUT"
row 9 2 Write '..' "$SCOUT"
row 10 2 Write '../.tmp/reports/x.md' "$SCOUT"
row 11 2 Write '.tmp/reports/..' "$SCOUT"
row 12 0 Write '.tmp/reports/a..b.md' "$SCOUT"
row 13 2 Write '.tmp/plan/x.md' "$SCOUT"
row 14 0 MultiEdit '.tmp/reports/x.md' "$SCOUT"
row 15 2 MultiEdit 'src/x.kt' "$SCOUT"
row 16 2 Write '.tmp/reports/' "$SCOUT"

# Conductor globs
row 20 0 Write '.tmp/pipeline-state.yaml' "$CONDUCTOR_1" "$CONDUCTOR_2" "$CONDUCTOR_3"
row 21 0 Edit '.tmp/tasks/ai-setup/tasks.yaml' "$CONDUCTOR_1" "$CONDUCTOR_2" "$CONDUCTOR_3"
row 22 0 Write '.tmp/show-me/diagram.html' "$CONDUCTOR_1" "$CONDUCTOR_2" "$CONDUCTOR_3"
row 23 2 Write '.tmp/plan/x.md' "$CONDUCTOR_1" "$CONDUCTOR_2" "$CONDUCTOR_3"
row 24 2 Write '.tmp/tasks/ai-setup/subtask_01.yaml' "$CONDUCTOR_1" "$CONDUCTOR_2" "$CONDUCTOR_3"

# Odd paths, glob handling
row 30 0 Write '.tmp/reports/my report.md' "$SCOUT"
row 31 2 Write 'src/my file.kt' "$SCOUT"
row 32 2 Write '.tmp/reports/x.md'
row 33 0 Write 'docs/a.md' "$SCOUT" 'docs/*'
row 34 0 Write '.tmp/reports/x.md' '*.nothing' "$SCOUT"

# Other tools pass untouched
check 40 0 'Read tool' '{"tool_name":"Read","tool_input":{"file_path":"src/x.kt"}}' "$SCOUT"
check 41 0 'Bash tool' '{"tool_name":"Bash","tool_input":{"command":"ls"}}' "$SCOUT"

# Fail closed
check 50 2 'malformed JSON' 'not json{' "$SCOUT"
check 51 2 'empty input' '' "$SCOUT"
check 52 2 'Write without file_path' '{"tool_name":"Write","tool_input":{}}' "$SCOUT"
check 53 2 'Write with empty file_path' '{"tool_name":"Write","tool_input":{"file_path":""}}' "$SCOUT"
check 54 2 'NotebookEdit with file_path only' \
  '{"tool_name":"NotebookEdit","tool_input":{"file_path":".tmp/reports/n.ipynb"}}' "$SCOUT"
check 55 2 'missing tool_name' '{"tool_input":{"file_path":".tmp/reports/x.md"}}' "$SCOUT"

# Symlinks: a link below the allowed dir must not escape it (run from a sandbox cwd)
sandbox=$(cd -P "$(mktemp -d)" && pwd -P)
mkdir -p "$sandbox/outside" "$sandbox/work/.tmp/real" "$sandbox/work/src"
ln -s "$sandbox/outside" "$sandbox/work/.tmp/reports"
ln -s "$sandbox/work/src" "$sandbox/work/.tmp/plan"
ln -s "$sandbox/outside/f.md" "$sandbox/work/.tmp/real/link.md"
mkdir -p "$sandbox/work/.tmp/ok"
(
  cd "$sandbox/work" || exit 1
  row 70 2 Write '.tmp/reports/x.md' "$SCOUT"
  row 71 2 Write "$sandbox/work/.tmp/reports/new/x.md" "$SCOUT"
  row 72 2 Write '.tmp/real/link.md' '*.tmp/real/*'
  row 73 0 Write '.tmp/ok/new/x.md' '*.tmp/ok/*'
) >"$sandbox/out" 2>&1
cat "$sandbox/out"
grep -q '^FAIL' "$sandbox/out" && fails=$((fails + 1))
rm -rf "$sandbox"

# jq missing: run with a PATH that has no jq (hook must not need any other external command first)
empty_path=$(mktemp -d)
printf '%s' '{"tool_name":"Write","tool_input":{"file_path":".tmp/reports/x.md"}}' \
  | PATH="$empty_path" "$BASH" "$hook" "$SCOUT" >/dev/null 2>&1
actual=$?
rmdir "$empty_path"
if [[ "$actual" == 2 ]]; then
  echo "PASS 60 2 jq missing"
else
  echo "FAIL 60 2 (got $actual) jq missing"
  fails=$((fails + 1))
fi

if [[ "$fails" -gt 0 ]]; then
  echo "$fails row(s) FAILED" >&2
  exit 1
fi
echo "all rows passed"
