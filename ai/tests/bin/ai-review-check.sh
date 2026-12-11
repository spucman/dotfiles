#!/usr/bin/env bash
# Sandbox test for ai/bin/ai-review-check: hand-written fixtures, stdin, missing file, --scope forms, and
# agreement with ai/evals/nitpick/score-mechanical.sh on a fixture ledger (always) and on saved ledger reports
# (when .tmp/reports/ab/ exists).
# Usage: ai-review-check.sh   (run it under `bash` and `/bin/bash`; the tool runs under the same shell)
# Temp files only; the real ~ is never touched. Prints "PASS|FAIL <case>" plus one line per failed assertion;
# exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
REPO_DIR=$REPO_ROOT
CHECK="$AI_DIR/bin/ai-review-check"
SCORER="$AI_DIR/evals/nitpick/score-mechanical.sh"
LEDGER_DIR="$REPO_DIR/.tmp/reports/ab"
AGREE_SAMPLE="${AI_REVIEW_CHECK_AGREE_SAMPLE:-24}"

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/ai-review-check-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

fails=0
case_fails=0
OUT="" RC=0

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

assert_rc() { # expected label
  [[ "$RC" == "$1" ]] || fail "$2: expected exit $1, got $RC; output: $OUT"
}

assert_has() { # substring label
  [[ "$OUT" == *"$1"* ]] || fail "$2: expected output to contain '$1', got '$OUT'"
}

assert_lacks() { # substring label
  [[ "$OUT" != *"$1"* ]] || fail "$2: expected output without '$1', got '$OUT'"
}

assert_out() { # exact-output label
  [[ "$OUT" == "$1" ]] || fail "$2: expected '$1', got '$OUT'"
}

run_check() { # args...   (stdin passes through)
  OUT=$("$CHECK" "$@" 2>&1)
  RC=$?
}

finish_case() { # name
  if [[ $case_fails -eq 0 ]]; then
    echo "PASS $1"
  else
    echo "FAIL $1"
    fails=$((fails + 1))
  fi
  case_fails=0
}

# ---- fixtures ---------------------------------------------------------------------------
write_report() { # file scope-line critical-line verdict-line
  cat >"$1" <<EOF
## Code Review — fixture change

$2

### Summary
One finding.

### Findings

#### Critical
$3

#### Important
- **Missing guard** (\`src/A.java:12\`) — null deref → NPE on empty input

### Verdict
$4
EOF
}

GOOD_SCOPE='Scope: ran standard (pass-1, pass-2, pass-3, stack, pass-4, prove); skipped security; stack: jvm (pom.xml); n/a: none'
GOOD_CRIT='- **Hardcoded key** PROVEN (static) (`src/A.java:3`) — secret literal in source'
GOOD_VERDICT='- [x] CHANGES_REQUESTED — Critical issues'
OK_VERDICT='- [x] COMMENT — Important issues'

write_report "$TMP_ROOT/valid.md" "$GOOD_SCOPE" "$GOOD_CRIT" "$GOOD_VERDICT"
write_report "$TMP_ROOT/crit-unproven.md" "$GOOD_SCOPE" \
  '- **Maybe a key** (`src/A.java:3`) — looks like a secret' "$GOOD_VERDICT"
write_report "$TMP_ROOT/approved-partial.md" \
  'Scope: ran pass-1; skipped pass-2, pass-3, pass-4; stack: none; n/a: none' \
  '- None' '- [x] APPROVED — Safe to merge'
write_report "$TMP_ROOT/no-stack.md" \
  'Scope: ran standard (pass-1, pass-2, pass-3, stack, pass-4, prove); skipped security; n/a: none' \
  "$GOOD_CRIT" "$GOOD_VERDICT"
write_report "$TMP_ROOT/approved-full.md" \
  'Scope: ran standard; skipped security; stack: none; n/a: none' '- None' '- [x] APPROVED — Safe to merge'
write_report "$TMP_ROOT/approved-sec.md" \
  'Scope: ran standard, security; skipped none; stack: none; n/a: none' '- None' '- [x] APPROVED — Safe to merge'
write_report "$TMP_ROOT/cr-no-critical.md" "$GOOD_SCOPE" '- None' "$GOOD_VERDICT"
write_report "$TMP_ROOT/jvm-in-none.md" \
  'Scope: ran standard; skipped security; stack: none; n/a: none' '- None' "$OK_VERDICT"
printf '%s\n' '- **jvm-3** flagged' >>"$TMP_ROOT/jvm-in-none.md"
write_report "$TMP_ROOT/no-scope.md" '' '- None' "$OK_VERDICT"
cat >"$TMP_ROOT/colon-head.md" <<EOF
## Code Review: colon form

$GOOD_SCOPE

### Verdict
$OK_VERDICT
EOF
cat >"$TMP_ROOT/candidate.md" <<EOF
## Code Review — candidate

$GOOD_SCOPE

#### Critical
- None

#### Important
- **Possible race** Critical candidate: run X to prove (\`src/A.java:9\`)

### Verdict
$OK_VERDICT
EOF
cat >"$TMP_ROOT/sec-form.md" <<EOF
## Code Review — security only

Scope: ran §4, security, pass-4, prove; skipped pass-1, pass-2, pass-3, stack; stack: none; n/a: none

### Verdict
**Security:** PASS
EOF
: >"$TMP_ROOT/empty.md"

# ---- hand-written fixtures --------------------------------------------------------------
run_check "$TMP_ROOT/valid.md"
assert_rc 0 "valid report"
assert_out "OK" "valid report"
finish_case "valid report -> OK"

run_check "$TMP_ROOT/crit-unproven.md"
assert_rc 1 "critical without PROVEN"
assert_has "FAIL critical-proven:" "critical without PROVEN"
finish_case "Critical finding without PROVEN -> FAIL"

run_check "$TMP_ROOT/approved-partial.md"
assert_rc 1 "APPROVED partial scope"
assert_has "FAIL verdict-scope:" "APPROVED partial scope"
finish_case "APPROVED with partial scope (report Scope line) -> FAIL"

run_check --scope 'pass-1, pass-2' "$TMP_ROOT/approved-full.md"
assert_rc 1 "APPROVED with --scope partial"
assert_has "FAIL verdict-scope:" "APPROVED with --scope partial"
finish_case "APPROVED with partial --scope argument -> FAIL"

run_check "$TMP_ROOT/no-stack.md"
assert_rc 1 "missing stack:"
assert_has "FAIL scope-stack:" "missing stack:"
finish_case "Scope line missing stack: -> FAIL"

# ---- further rules ----------------------------------------------------------------------
run_check "$TMP_ROOT/approved-full.md"
assert_rc 0 "APPROVED standard"
assert_out "OK" "APPROVED standard"
finish_case "APPROVED with scope standard -> OK"

run_check "$TMP_ROOT/approved-sec.md"
assert_rc 0 "APPROVED standard+security"
finish_case "APPROVED with standard + security -> OK"

run_check --scope 'standard, security' "$TMP_ROOT/approved-full.md"
assert_rc 0 "--scope standard, security"
finish_case "--scope 'standard, security' -> OK"

run_check --scope 'prove (original scope: standard)' "$TMP_ROOT/approved-full.md"
assert_rc 0 "--scope prove (original scope: standard)"
finish_case "--scope 'prove (original scope: standard)' follows the original scope -> OK"

run_check --scope '§4, security, pass-4, prove' "$TMP_ROOT/approved-full.md"
assert_rc 1 "--scope security-only form"
assert_has "FAIL verdict-scope:" "--scope security-only form"
finish_case "--scope '§4, security, pass-4, prove' with APPROVED -> FAIL"

run_check --scope 'bogus-item' "$TMP_ROOT/valid.md"
assert_rc 2 "--scope invalid item"
assert_has "bogus-item" "--scope invalid item"
finish_case "--scope with an unknown item -> exit 2"

run_check "$TMP_ROOT/cr-no-critical.md"
assert_rc 1 "CHANGES_REQUESTED without PROVEN Critical"
assert_has "FAIL verdict-critical:" "CHANGES_REQUESTED without PROVEN Critical"
finish_case "CHANGES_REQUESTED without a PROVEN Critical -> FAIL"

run_check "$TMP_ROOT/jvm-in-none.md"
assert_rc 1 "jvm rule id in stack none"
assert_has "FAIL jvm-rule-without-stack:" "jvm rule id in stack none"
finish_case "jvm-* rule ID with stack: none -> FAIL"

run_check "$TMP_ROOT/no-scope.md"
assert_rc 1 "no Scope line"
assert_has "FAIL scope-line:" "no Scope line"
finish_case "missing Scope line -> FAIL"

run_check "$TMP_ROOT/colon-head.md"
assert_rc 1 "colon heading"
assert_has "FAIL heading:" "colon heading"
finish_case "heading not '## Code Review — …' -> FAIL"

run_check "$TMP_ROOT/candidate.md"
assert_rc 1 "candidate outside NHR"
assert_has "FAIL candidate-section:" "candidate outside NHR"
finish_case "Critical candidate outside Needs human review -> FAIL"

run_check "$TMP_ROOT/sec-form.md"
assert_rc 0 "security-only form"
finish_case "security-only scope form without verdict boxes -> OK"

run_check "$TMP_ROOT/empty.md"
assert_rc 1 "empty report"
assert_has "FAIL heading:" "empty report"
assert_has "FAIL scope-line:" "empty report"
finish_case "empty file -> FAIL heading and scope-line"

write_report "$TMP_ROOT/two-bad.md" \
  'Scope: ran pass-1; skipped pass-2; n/a: none' '- **Maybe** (`A.java:1`) — x' '- [x] APPROVED — Safe to merge'
run_check "$TMP_ROOT/two-bad.md"
assert_rc 1 "several violations"
assert_has "FAIL critical-proven:" "several violations"
assert_has "FAIL scope-stack:" "several violations"
assert_has "FAIL verdict-scope:" "several violations"
[[ $(printf '%s\n' "$OUT" | grep -c '^FAIL ') -eq 3 ]] || fail "several violations: expected 3 FAIL lines, got: $OUT"
finish_case "several violations -> one FAIL line each, exit 1"

run_check "$TMP_ROOT/valid.md" "$TMP_ROOT/valid.md"
assert_rc 2 "two files"
finish_case "two report files -> exit 2"

# ---- stdin and missing file -------------------------------------------------------------
OUT=$("$CHECK" <"$TMP_ROOT/valid.md" 2>&1)
RC=$?
assert_rc 0 "stdin implicit"
assert_out "OK" "stdin implicit"
finish_case "stdin input -> OK"

OUT=$("$CHECK" - <"$TMP_ROOT/crit-unproven.md" 2>&1)
RC=$?
assert_rc 1 "stdin dash"
assert_has "FAIL critical-proven:" "stdin dash"
finish_case "stdin via '-' -> FAIL"

run_check "$TMP_ROOT/does-not-exist.md"
assert_rc 2 "missing file"
assert_has "does-not-exist.md" "missing file"
assert_lacks "OK" "missing file"
finish_case "missing file -> exit 2 with a clear message"

run_check --bogus-flag "$TMP_ROOT/valid.md"
assert_rc 2 "unknown option"
finish_case "unknown option -> exit 2"

# ---- invoked through a symlink (as link_bin installs it) ---------------------------------
mkdir -p "$TMP_ROOT/bin"
ln -s "$CHECK" "$TMP_ROOT/bin/ai-review-check"
OUT=$("$TMP_ROOT/bin/ai-review-check" "$TMP_ROOT/valid.md" 2>&1)
RC=$?
assert_rc 0 "via symlink"
assert_out "OK" "via symlink"
finish_case "run through a symlink finds the lib"

# ---- rf_parse over several files = the single-file outputs, each preceded by a `file` marker ----
# shellcheck source=../../lib/review-format.sh
source "$AI_DIR/lib/review-format.sh"
: >"$TMP_ROOT/empty.md"
expected=""
for f in "$TMP_ROOT/valid.md" "$TMP_ROOT/no-scope.md" "$TMP_ROOT/colon-head.md" "$TMP_ROOT/candidate.md"; do
  expected="$expected$(printf 'file\t%s\n' "$f")
$(rf_parse "$f")
"
done
OUT=$(rf_parse "$TMP_ROOT/valid.md" "$TMP_ROOT/no-scope.md" "$TMP_ROOT/empty.md" "$TMP_ROOT/colon-head.md" \
  "$TMP_ROOT/candidate.md")
[[ "$OUT" == "${expected%$'\n'}" ]] || fail "multi-file rf_parse differs from the per-file outputs"
OUT=$(rf_parse "$TMP_ROOT/valid.md")
[[ "$OUT" != *"file"$'\t'* ]] || fail "single-file rf_parse printed a file marker"
OUT=$(RF_MULTI=1 rf_parse "$TMP_ROOT/valid.md")
[[ "$OUT" == "file"$'\t'"$TMP_ROOT/valid.md"* ]] || fail "RF_MULTI=1 lacks the file marker"
finish_case "rf_parse: N files in one run equal the single-file outputs with file markers"

# ---- agreement with score-mechanical on saved ledger reports -----------------------------
# score-mechanical scores one run dir; build one per report (report + usage.json) and compare the shared rules.
score_field() { # summary-prefix  -> first integer after the prefix, from $SCORE
  printf '%s\n' "$SCORE" | sed -n "s/^$1: \([0-9]*\)\/.*/\1/p;s/^$1 \([0-9]*\)\/.*/\1/p" | head -1
}

agree_one() { # report-path ledger-dir
  local report="$1" ledger="$2" base dir has_scope has_crit has_head
  base=$(basename "$report" .report.md)
  dir="$TMP_ROOT/agree/$base"
  mkdir -p "$dir"
  cp "$report" "$dir/$base.report.md"
  cp "$ledger/$base.usage.json" "$dir/$base.usage.json"
  SCORE=$(bash "$SCORER" "$dir" --include-invalid 2>&1) || { fail "$base: score-mechanical failed: $SCORE"; return; }
  has_scope=$(score_field 'Scope line present')
  has_crit=$(score_field 'runs with a #### Critical entry lacking PROVEN')
  has_head=$(score_field "heading exactly '## Code Review — …'")
  run_check "$report"
  if [[ "$has_scope" == 1 ]]; then assert_lacks "FAIL scope-line:" "$base scope"; else assert_has "FAIL scope-line:" "$base scope"; fi
  if [[ "$has_crit" == 1 ]]; then assert_has "FAIL critical-proven:" "$base critical"; else assert_lacks "FAIL critical-proven:" "$base critical"; fi
  if [[ "$has_head" == 1 ]]; then assert_lacks "FAIL heading:" "$base heading"; else assert_has "FAIL heading:" "$base heading"; fi
}

# agree_ledger <dir> <sample>: agree_one on every <step>-th report of a ledger dir; sets PICKED
agree_ledger() {
  local ledger="$1" sample="$2" reports step n=0 report base
  reports=("$ledger"/*.report.md)
  PICKED=0
  [[ -f "${reports[0]}" ]] || return 0
  step=$((${#reports[@]} / sample))
  [[ $step -ge 1 ]] || step=1
  for report in "${reports[@]}"; do
    n=$((n + 1))
    [[ $((n % step)) -eq 0 ]] || continue
    base=$(basename "$report" .report.md)
    [[ -f "$ledger/$base.usage.json" ]] || continue
    agree_one "$report" "$ledger"
    PICKED=$((PICKED + 1))
  done
}

# fixture ledger (always runs): the hand-written reports above, each with a usage.json
FIXTURE_LEDGER="$TMP_ROOT/ledger"
mkdir -p "$FIXTURE_LEDGER"
for name in valid crit-unproven no-scope colon-head jvm-in-none candidate approved-partial; do
  cp "$TMP_ROOT/$name.md" "$FIXTURE_LEDGER/fx_$name.report.md"
  printf '{"run_id":"fx_%s","scenario":"core","tool":"claude","arm_dir":"/x/nitpick-arm-A","valid":true}\n' \
    "$name" >"$FIXTURE_LEDGER/fx_$name.usage.json"
done
agree_ledger "$FIXTURE_LEDGER" 100
[[ $PICKED -eq 7 ]] || fail "fixture ledger: expected 7 reports compared, got $PICKED"
finish_case "agrees with score-mechanical on $PICKED fixture-ledger reports (scope, critical, heading)"

if [[ -d "$LEDGER_DIR" ]]; then
  agree_ledger "$LEDGER_DIR" "$AGREE_SAMPLE"
  [[ $PICKED -gt 0 ]] || fail "no ledger report sampled"
  finish_case "agrees with score-mechanical on $PICKED saved ledger reports (scope, critical, heading)"
else
  echo "SKIP real-ledger agreement (no .tmp/reports/ab); the fixture ledger above still ran"
fi

[[ $fails -eq 0 ]] || { echo "$fails case(s) failed"; exit 1; }
exit 0
