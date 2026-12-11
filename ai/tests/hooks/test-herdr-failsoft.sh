#!/usr/bin/env bash
# Test for the fail-soft SessionStart herdr hook command in config/claude/settings.json.
# Usage: test-herdr-failsoft.sh [settings-path]   (default: config/claude/settings.json)
# Prints "PASS|FAIL <label>"; exits 1 on any FAIL.

if ! command -v jq >/dev/null 2>&1; then
  echo "test requires jq" >&2
  exit 1
fi

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
settings="${1:-$REPO_ROOT/config/claude/settings.json}"
fails=0
sandboxes=()

cleanup() {
  local sb
  for sb in "${sandboxes[@]}"; do
    rm -rf "$sb"
  done
}
trap cleanup EXIT

# report <label> <0|1>   (0 = pass)
report() {
  if [[ "$2" == "0" ]]; then
    echo "PASS $1"
  else
    echo "FAIL $1"
    fails=$((fails + 1))
  fi
}

# new_sandbox: sets $sb to a fresh empty HOME
new_sandbox() {
  sb=$(mktemp -d)
  sandboxes+=("$sb")
}

jq . "$settings" >/dev/null 2>&1
report "settings.json parses with jq" $?

cmd=$(jq -r '[.hooks.SessionStart[].hooks[].command | select(contains("herdr-agent-state"))] | first // empty' \
  "$settings" 2>/dev/null)
[[ -n "$cmd" ]]
report "SessionStart herdr command found" $?

# (a) herdr script absent -> silent, exit 0
new_sandbox
out=$(HOME="$sb" sh -c "$cmd" </dev/null 2>&1)
rc=$?
[[ "$rc" == "0" && -z "$out" ]]
report "absent herdr script: exit 0 and silent (rc=$rc)" $?

# (b) herdr script present (stub) -> runs with argument `session`
new_sandbox
mkdir -p "$sb/.claude/hooks"
printf '#!/usr/bin/env bash\necho "stub-args:$*"\n' >"$sb/.claude/hooks/herdr-agent-state.sh"
out=$(HOME="$sb" sh -c "$cmd" </dev/null 2>&1)
rc=$?
[[ "$rc" == "0" && "$out" == "stub-args:session" ]]
report "present herdr script: stub invoked with 'session' (rc=$rc, out=$out)" $?

if [[ "$fails" -gt 0 ]]; then
  echo "$fails FAIL"
  exit 1
fi
echo "all passed"
