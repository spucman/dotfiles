#!/usr/bin/env bash
# Tests ai/evals/nitpick/run-gate.sh without running paid evals: usage, dry run, jq preflight, like-for-like baseline.
# Prints "PASS|FAIL <case>" plus one line per failed assertion; exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../lib.sh"
GATE="$AI_DIR/evals/nitpick/run-gate.sh"
fails=0
case_fails=0
fail() { echo "  FAIL: $1"; case_fails=$((case_fails + 1)); }
finish() { if [[ $case_fails -eq 0 ]]; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; case_fails=0; }

SCEN=$(ls "$AI_DIR/evals/nitpick/scenarios" | head -1)

# 1: no scenario -> usage, exit 2
out=$(bash "$GATE" 2>&1); rc=$?
[[ $rc -eq 2 ]] || fail "no args: rc $rc, expected 2"
finish "usage"

# 2: dry run prints both tools and the pass criteria, exits 0
out=$(bash "$GATE" --dry-run "$SCEN" 2>&1); rc=$?
[[ $rc -eq 0 ]] || fail "dry run rc $rc"
grep -q "Pass criteria" <<<"$out" || fail "dry run lacks pass criteria"
grep -q "dry run: nothing executed" <<<"$out" || fail "dry run lacks the final line"
finish "dry-run"

# 3: jq missing -> exit 1 before any run (no tool CLI is needed to reach the check)
fake=$(mktemp -d)
for c in git dirname bash cat find sed awk cut tail printf mkdir; do
  p=$(command -v "$c" 2>/dev/null) && [[ "$p" == /* ]] && ln -s "$p" "$fake/$c"
done
out=$(PATH="$fake" bash "$GATE" "$SCEN" 2>&1); rc=$?
rm -rf "$fake"
[[ $rc -eq 1 ]] || fail "no jq: rc $rc, expected 1"
grep -q "jq" <<<"$out" || fail "no jq: message does not name jq: $out"
finish "jq-preflight"

# 4: the baseline mean is filtered by effort and prompt (static check of the jq filter)
grep -q 'effort == \$e' "$GATE" || fail "mean_io does not filter on effort"
grep -q 'prompt == \$p' "$GATE" || fail "mean_io does not filter on prompt"
finish "like-for-like"

[[ $fails -eq 0 ]]
