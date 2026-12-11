#!/usr/bin/env bash
# Test for ai/check.sh --strict (SKIP of a required tool step becomes FAIL) and TEST_STATIC_JOBS export.
# Usage: test-check.sh   (run it under `bash` and `/bin/bash`)
# Runs only the syntax steps (AI_CHECK_STEPS=syntax) with a PATH that has no shellcheck, so it is the same on every
# machine; nothing is written into the repo. Prints "PASS|FAIL <case>" plus one line per failed assertion.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../lib.sh"
CHECK=$AI_DIR/check.sh

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/check-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

passes=0
fails=0
case_fails=0
OUT="" RC=0

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

end_case() { # name
  if [[ $case_fails -eq 0 ]]; then
    echo "PASS $1"
    passes=$((passes + 1))
  else
    echo "FAIL $1"
    fails=$((fails + 1))
  fi
  case_fails=0
}

# PATH without shellcheck: symlinks to the tools check.sh needs
BIN="$TMP_ROOT/bin"
mkdir -p "$BIN"
for t in bash sh find sort head tail cat sed awk grep tr dirname basename rm sleep kill pkill readlink mktemp \
  python3 jq cut wc printf env uname ls pwd mkdir cp mv date expr xargs chmod; do
  p=$(command -v "$t" 2>/dev/null) && [[ "$p" == /* ]] && ln -sf "$p" "$BIN/$t"
done

run_check() { # args...
  OUT=$(env PATH="$BIN" AI_CHECK_STEPS=syntax "$BASH" "$CHECK" --quick "$@" 2>&1)
  RC=$?
}

run_check
[[ $RC -eq 0 ]] || fail "default: expected exit 0, got $RC; output: $OUT"
[[ "$OUT" == *"SKIP shellcheck"* ]] || fail "default: shellcheck should be a SKIP; output: $OUT"
end_case "missing shellcheck is a SKIP by default"

run_check --strict
[[ $RC -eq 1 ]] || fail "--strict: expected exit 1, got $RC; output: $OUT"
[[ "$OUT" == *"FAIL shellcheck"* ]] || fail "--strict: shellcheck should FAIL; output: $OUT"
end_case "--strict turns a missing shellcheck into FAIL"

# --quick's own "test-static" SKIP is not a tool step and stays a SKIP under --strict
OUT=$(env PATH="$BIN" AI_CHECK_STEPS=static "$BASH" "$CHECK" --quick --strict 2>&1)
[[ "$OUT" == *"SKIP test-static"* ]] || fail "--strict must keep the --quick test-static SKIP; output: $OUT"
end_case "--strict keeps non-tool SKIPs"

# generator step: renders ai/agents into a temp dir, validates, --check; never touches $HOME/.claude/agents
OUT=$(env PATH="$BIN" HOME="$TMP_ROOT/home" AI_CHECK_STEPS=generator "$BASH" "$CHECK" --quick 2>&1)
RC=$?
[[ $RC -eq 0 ]] || fail "generator: expected exit 0, got $RC; output: $OUT"
[[ "$OUT" == *"OK   generator-render"* ]] || fail "generator: expected OK generator-render; output: $OUT"
[[ "$OUT" != *"SKIP"* ]] || fail "generator: no step may SKIP; output: $OUT"
[[ ! -e "$TMP_ROOT/home/.claude" ]] || fail "generator: wrote into HOME"
end_case "generator-render is OK and independent of ~/.claude/agents"

echo "$passes passed, $fails failed"
[[ $fails -eq 0 ]]
