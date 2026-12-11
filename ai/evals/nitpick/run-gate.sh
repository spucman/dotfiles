#!/usr/bin/env bash
# Reduced eval gate (decision Q4) for a nitpick wording change: arm B only, 1 repeat, Sonnet, both tools.
# Runs run-matrix.sh once per scenario and tool, then prints per scenario: run validity, the mechanical
# bug-cite table of score-mechanical.sh, and the whole-run token ratio of B against the arm-A runs in the ledger dir.
# Costs model tokens: run it by hand, never from check.sh. The run-matrix.sh runs are real unless --dry-run.
#
# Usage: run-gate.sh [--dry-run] <scenario>...
#   --dry-run  print the run-matrix.sh commands and the pass criteria; run nothing, check no CLI
# Env: NITPICK_AB_DIR (default <repo>/.tmp/reports/ab), NITPICK_SCENARIOS_DIR
# Exit: 0 every run valid and every token ratio <= 1.15 (manual criteria still to be read), 1 gate failed or a tool CLI is missing,
#       2 usage.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
SCENARIOS_DIR="${NITPICK_SCENARIOS_DIR:-$SCRIPT_DIR/scenarios}"
AB_DIR="${NITPICK_AB_DIR:-$REPO_ROOT/.tmp/reports/ab}"
MAX_RATIO=1.15
TOOLS="opencode claude"

usage() {
  echo "usage: run-gate.sh [--dry-run] <scenario>...   (scenarios under $SCENARIOS_DIR)" >&2
  exit 2
}

dry_run=0
scenarios=()
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry_run=1 ;;
    -h | --help) usage ;;
    -*) usage ;;
    *) scenarios+=("$1") ;;
  esac
  shift
done
[ "${#scenarios[@]}" -gt 0 ] || usage
for s in "${scenarios[@]}"; do
  [ -d "$SCENARIOS_DIR/$s" ] || { echo "run-gate: unknown scenario: $s" >&2; usage; }
done

if [ "$dry_run" -eq 0 ]; then
  command -v jq >/dev/null 2>&1 || { echo "run-gate: jq not found in PATH (needed for the token ratio); install it before a paid run" >&2; exit 1; }
  for t in $TOOLS; do
    command -v "$t" >/dev/null 2>&1 || { echo "run-gate: tool CLI '$t' not found in PATH" >&2; exit 1; }
  done
fi

cat <<EOF
Reduced gate: arm B, 1 repeat, model sonnet, tools: $TOOLS
Pass criteria:
  1. the seeded fire case fires (bug cite match in the scorer table below)
  2. no new unmatched Important/Critical finding (read the report)
  3. decoys stay quiet (no Important/Critical on a truth.md look-alike)
  4. token ratio B/A <= $MAX_RATIO (whole-run input+output, mean of arm-A runs in $AB_DIR)
EOF

# mean(input+output) of valid usage files for arm/scenario/tool with the same effort and prompt as the compared run; empty when none
mean_io() { # arm scenario tool effort prompt
  find "$AB_DIR" -name '*.usage.json' -exec cat {} + 2>/dev/null |
    jq -s --arg a "$1" --arg s "$2" --arg t "$3" --arg e "$4" --arg p "$5" \
      '[.[] | select(.arm == $a and .scenario == $s and .variant == "" and .tool == $t and .model == "sonnet"
                     and .effort == $e and .prompt == $p and .valid == true) | .tokens.total_io]
       | if length == 0 then empty else (add / length) end' 2>/dev/null || true
}

failed=0
for s in "${scenarios[@]}"; do
  for t in $TOOLS; do
    cmd=("$SCRIPT_DIR/run-matrix.sh" --scenario "$s" --arm B --tool "$t" --model sonnet --repeat 1)
    if [ "$dry_run" -eq 1 ]; then
      cmd+=(--dry-run)
      printf '\n[%s/%s] ' "$s" "$t"
      printf ' %q' "${cmd[@]}"
      printf '\n'
      "${cmd[@]}"
      continue
    fi
    printf '\n== %s / %s ==\n' "$s" "$t"
    rc=0
    out="$("${cmd[@]}")" || rc=$?
    printf '%s\n' "$out"
    if [ "$rc" -ne 0 ]; then
      echo "FAIL $s/$t: run-matrix exit $rc (3 = invalid run, repeat it)"
      failed=1
      continue
    fi
    run_id="$(printf '%s\n' "$out" | sed -nE 's/^run #[0-9]+ ([^ ]+) valid=.*/\1/p' | tail -1)"
    usage_file="$AB_DIR/$run_id.usage.json"
    [ -n "$run_id" ] && [ -f "$usage_file" ] || { echo "FAIL $s/$t: no usage file for run '$run_id'"; failed=1; continue; }
    b="$(jq -r '.tokens.total_io // 0' "$usage_file")"
    effort="$(jq -r '.effort // ""' "$usage_file")"
    prompt_name="$(jq -r '.prompt // "default"' "$usage_file")"
    a="$(mean_io A "$s" "$t" "$effort" "$prompt_name")"
    if [ -z "$a" ] || [ "$a" = 0 ]; then
      echo "WARN $s/$t: no arm-A baseline (effort $effort, prompt $prompt_name) in $AB_DIR; token ratio not checked (B total_io $b)"
    else
      ratio="$(awk -v b="$b" -v a="$a" 'BEGIN{printf "%.2f", b / a}')"
      if awk -v r="$ratio" -v m="$MAX_RATIO" 'BEGIN{exit !(r <= m)}'; then
        echo "PASS $s/$t: token ratio $ratio (B $b / A mean $a, max $MAX_RATIO)"
      else
        echo "FAIL $s/$t: token ratio $ratio exceeds $MAX_RATIO (B $b / A mean $a)"
        failed=1
      fi
    fi
    "$SCRIPT_DIR/score-mechanical.sh" "$AB_DIR" --scenario "$s" --tool "$t" --model sonnet --bugs "$s" \
      --date "$(printf %s "${run_id##*_}" | cut -d- -f1)" 2>/dev/null | sed -n '1,40p' || true
    echo "report (read for criteria 2 and 3): $AB_DIR/$run_id.report.md"
  done
done

if [ "$dry_run" -eq 1 ]; then
  echo
  echo "dry run: nothing executed"
  exit 0
fi
echo
if [ "$failed" -eq 0 ]; then
  echo "gate: runs valid, token ratios ok; criteria 1-3 need the reports read"
else
  echo "gate: FAILED (see FAIL lines)"
  exit 1
fi
