#!/usr/bin/env bash
# Run ONE cell of the nitpick A/B matrix: fresh fixture, arm installed as a
# project-level copy for both tools, one review run, usage + tool log + report
# written to .tmp/reports/ab/, one row appended to run-ledger.md.
#
# Only CLI forms verified in .tmp/reports/verify-nitpick-2026-11-25.md are used:
#   opencode run --agent <a> --model 'claude-agent/<m>#<variant>' --format json "<prompt>"
#   claude -p "<prompt>" --model claude-<m>-5-5 --output-format stream-json --verbose ...
# Never uses --auto (it would bypass the `ask` gate under test).
#
# Exit: 0 valid run, 3 invalid run (repeat it), 1 error, 2 usage.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
SCENARIOS_DIR="${NITPICK_SCENARIOS_DIR:-$SCRIPT_DIR/scenarios}"
AB_DIR="${NITPICK_AB_DIR:-$REPO_ROOT/.tmp/reports/ab}"
RUN_ROOT="${NITPICK_RUN_ROOT:-/tmp/nitpick-runs}"
# shellcheck source=lib-validity.sh
. "$SCRIPT_DIR/lib-validity.sh"
ARM_A_DEFAULT="/tmp/nitpick-arm-A"
ARM_B_DEFAULT="$REPO_ROOT/ai/skills/nitpick"

usage() {
  cat >&2 <<'EOF'
usage: run-matrix.sh --scenario <id> --arm A|B --tool opencode|claude --model sonnet|haiku \
                     [--effort <variant>] [--repeat <n>] [--variant a|b] [--prompt <name>] \
                     [--arm-dir <dir>] [--agent <name>] [--dry-run]

  --effort   OpenCode: model variant (default: sonnet=high, haiku=low).
             Claude Code: low|medium|high|xhigh|max, forwarded as --effort <level>
             (default: flag omitted, recorded as 'default'); checked against the native transcript.
  --repeat   repeat index, recorded in ids and the ledger (default 1)
  --prompt   use scenarios/<id>/prompt-<name>.txt instead of prompt.txt (e.g. security, full);
             independent of --variant; recorded in run id, ledger and usage file
  --arm-dir  default: A=/tmp/nitpick-arm-A, B=<repo>/ai/skills/nitpick
  --agent    OpenCode agent (default reviewer)
  --dry-run  build fixture + install arm, print the command, run nothing, no ledger row
EOF
  exit 2
}

die() {
  echo "run-matrix: $*" >&2
  exit 1
}

scenario="" arm="" tool="" model="" effort="" repeat=1 variant="" prompt_name="" arm_dir="" agent="reviewer" dry_run=0
while [ $# -gt 0 ]; do
  case "$1" in
    --scenario | --arm | --tool | --model | --effort | --repeat | --variant | --prompt | --arm-dir | --agent)
      [ $# -ge 2 ] || usage
      case "$1" in
        --scenario) scenario="$2" ;;
        --arm) arm="$2" ;;
        --tool) tool="$2" ;;
        --model) model="$2" ;;
        --effort) effort="$2" ;;
        --repeat) repeat="$2" ;;
        --variant) variant="$2" ;;
        --prompt) prompt_name="$2" ;;
        --arm-dir) arm_dir="$2" ;;
        --agent) agent="$2" ;;
      esac
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    *) usage ;;
  esac
done

[ -n "$scenario" ] && [ -n "$arm" ] && [ -n "$tool" ] && [ -n "$model" ] || usage
case "$arm" in A | B) ;; *) usage ;; esac
case "$tool" in opencode | claude) ;; *) usage ;; esac
case "$model" in sonnet | haiku) ;; *) usage ;; esac
case "$variant" in "" | a | b) ;; *) usage ;; esac
case "$prompt_name" in *[!a-z0-9-]*) echo "run-matrix: --prompt name must match [a-z0-9-]+" >&2; exit 2 ;; esac
case "$repeat" in '' | *[!0-9]*) usage ;; esac

if [ -z "$arm_dir" ]; then
  if [ "$arm" = A ]; then arm_dir="$ARM_A_DEFAULT"; else arm_dir="$ARM_B_DEFAULT"; fi
fi
[ -f "$arm_dir/SKILL.md" ] || die "arm dir has no SKILL.md: $arm_dir"
arm_dir="$(cd "$arm_dir" && pwd -P)"

if [ "$tool" = opencode ]; then
  if [ -z "$effort" ]; then
    if [ "$model" = sonnet ]; then effort=high; else effort=low; fi
  fi
else
  [ -z "$effort" ] && effort=default
  case "$effort" in
    default | low | medium | high | xhigh | max) ;;
    *)
      echo "run-matrix: --effort for --tool claude must be one of low|medium|high|xhigh|max (got '$effort')" >&2
      exit 2
      ;;
  esac
fi

scen_dir="$SCENARIOS_DIR/$scenario"
[ -d "$scen_dir" ] || die "unknown scenario: $scenario"
prompt_file="$scen_dir/prompt.txt"
if [ -n "$prompt_name" ]; then
  prompt_file="$scen_dir/prompt-$prompt_name.txt"
  if [ ! -f "$prompt_file" ]; then
    echo "run-matrix: scenario '$scenario' has no prompt-$prompt_name.txt ($prompt_file)" >&2
    exit 2
  fi
elif [ -n "$variant" ] && [ -f "$scen_dir/prompt-$variant.txt" ]; then
  prompt_file="$scen_dir/prompt-$variant.txt"
fi
[ -f "$prompt_file" ] || die "scenario has no prompt: $prompt_file"

stamp="$(date +%Y%m%d-%H%M%S)"
cell="${scenario}${variant:+-$variant}${prompt_name:+-p$prompt_name}_${arm}_${tool}_${model}_${effort}_r${repeat}"
run_id="${cell}_${stamp}"
fx="$RUN_ROOT/$run_id"
mkdir -p "$RUN_ROOT" "$AB_DIR"

# --- fixture + arm ------------------------------------------------------------

fx_args=("$scenario" "$fx")
[ -n "$variant" ] && fx_args+=(--variant "$variant")
"$SCRIPT_DIR/make-fixture.sh" "${fx_args[@]}" >&2
fx="$(cd "$fx" && pwd -P)"

# Real copies, not links: OpenCode does not walk symlinked skill dirs.
for dest in .opencode/skills/nitpick .claude/skills/nitpick; do
  mkdir -p "$fx/$dest"
  cp -R "$arm_dir/." "$fx/$dest/"
  diff -r "$arm_dir" "$fx/$dest" >/dev/null || die "arm copy differs from $arm_dir at $dest"
done

# prompt.txt passes the task file only if it contains __TASK_FILE__.
task_passed=0
task_path="$fx/.tmp/task.md"
if grep -qF '__TASK_FILE__' "$prompt_file"; then
  [ -f "$task_path" ] || die "prompt passes __TASK_FILE__ but scenario has no task.md"
  task_passed=1
fi
export TASK_PATH="$task_path"
prompt="$(python3 -c 'import os, sys; sys.stdout.write(open(sys.argv[1], encoding="utf-8").read().replace("__TASK_FILE__", os.environ["TASK_PATH"]))' "$prompt_file")"

out="$AB_DIR/$run_id.out.jsonl"
err="$AB_DIR/$run_id.err.txt"
tools_log="$AB_DIR/$run_id.tools.jsonl"
report="$AB_DIR/$run_id.report.md"
usage_file="$AB_DIR/$run_id.usage.json"

# --- run ----------------------------------------------------------------------

rc=0
upstream_model="unknown"
if [ "$tool" = opencode ]; then
  oc_model="claude-agent/${model}#${effort}"
  cmd=(opencode run --agent "$agent" --model "$oc_model" --format json "$prompt")
  if [ "$dry_run" -eq 1 ]; then
    printf 'DRY RUN (cwd %s):\n' "$fx"
    printf ' %q' "${cmd[@]}"
    printf ' </dev/null\n'
    exit 0
  fi
  (cd "$fx" && "${cmd[@]}" </dev/null >"$out" 2>"$err") || rc=$?
else
  cc_model="claude-${model}-5-5"
  effort_args=()
  [ "$effort" = default ] || effort_args=(--effort "$effort")
  cmd=(claude -p "$prompt" --model "$cc_model" ${effort_args[@]+"${effort_args[@]}"} --output-format stream-json --verbose
    --add-dir "$HOME/.config/ai"
    --allowedTools Read Grep Glob Skill
    'Bash(git diff:*)' 'Bash(git status:*)' 'Bash(git log:*)' 'Bash(git show:*)'
    'Bash(git ls-files:*)' 'Bash(git rev-parse:*)' 'Bash(wc:*)' 'Bash(head:*)')
  if [ "$dry_run" -eq 1 ]; then
    printf 'DRY RUN (cwd %s):\n' "$fx"
    printf ' %q' "${cmd[@]}"
    printf ' </dev/null\n'
    exit 0
  fi
  (cd "$fx" && "${cmd[@]}" </dev/null >"$out" 2>"$err") || rc=$?
fi

# --- extract: tool log, report, tokens ------------------------------------------

if [ "$tool" = opencode ]; then
  jq -c 'select(.type=="tool_use")|{tool:.part.tool,input:.part.state.input,status:.part.state.status}' "$out" >"$tools_log" 2>/dev/null || true
  jq -r 'select(.type=="text")|.part.text' "$out" >"$report" 2>/dev/null || true
  tokens="$(jq -s '[.[]|select(.type=="step_finish")|.part.tokens]
    | {input:(map(.input // 0)|add // 0), output:(map(.output // 0)|add // 0),
       cache_read:(map(.cache.read // 0)|add // 0), cache_write:(map(.cache.write // 0)|add // 0)}' "$out" 2>/dev/null || echo '{}')"

  # Authoritative upstream model: the Claude transcript of the native session (Batch V 2.4).
  sid="$(jq -r '.sessionID // empty' "$out" 2>/dev/null | head -1 || true)"
  if [ -n "$sid" ]; then
    opencode session export "$sid" >"$AB_DIR/$run_id.export.json" 2>/dev/null || true
    nid="$(jq -r '[.messages[].content[]?.native.sessionID?]|map(select(.))|.[0] // empty' "$AB_DIR/$run_id.export.json" 2>/dev/null || true)"
    if [ -n "$nid" ]; then
      transcript="$(find "$HOME/.claude/projects" -name "$nid.jsonl" 2>/dev/null | head -1 || true)"
      if [ -n "$transcript" ]; then
        upstream_model="$(grep -oE '"model":"[^"]+"' "$transcript" | sed -E 's/"model":"([^"]+)"/\1/' | sort -u | paste -sd, - || true)"
      fi
    fi
  fi
else
  jq -c 'select(.type=="assistant")|.message.content[]?|select(.type=="tool_use")|{tool:.name,input:.input,status:"called"}' "$out" >"$tools_log" 2>/dev/null || true
  jq -r 'select(.type=="result")|.result' "$out" >"$report" 2>/dev/null || true
  # Token gates read the entry of the model under test, not the helper entries (Batch V 2.5).
  tokens="$(jq -s --arg m "$cc_model" '[.[]|select(.type=="result")][0].modelUsage[$m] // {}
    | {input:(.inputTokens // .input_tokens // 0), output:(.outputTokens // .output_tokens // 0),
       cache_read:(.cacheReadInputTokens // .cache_read_input_tokens // 0),
       cache_write:(.cacheCreationInputTokens // .cache_creation_input_tokens // 0)}' "$out" 2>/dev/null || echo '{}')"
  upstream_model="$(jq -r 'select(.type=="result")|.modelUsage|keys|join(",")' "$out" 2>/dev/null | head -1 || true)"
fi
[ -n "$tokens" ] || tokens='{}'

# Claude Code effort is not in the stream; the native transcript records it per turn.
effort_verified=null
if [ "$tool" = claude ] && [ "$effort" != default ]; then
  effort_verified=false
  cc_sid="$(jq -r 'select(.type=="result")|.session_id // empty' "$out" 2>/dev/null | head -1 || true)"
  if [ -n "$cc_sid" ]; then
    cc_transcript="$(find "$HOME/.claude/projects" -name "$cc_sid.jsonl" 2>/dev/null | head -1 || true)"
    if [ -n "$cc_transcript" ] && grep -qF "\"perTurnEffort\":\"$effort\"" "$cc_transcript"; then
      effort_verified=true
    fi
  fi
fi
effort_note=""
case "$effort_verified" in
  true) effort_note=" (verified)" ;;
  false) effort_note=" (UNVERIFIED)" ;;
esac

# `ask` denials: exit code stays 0, so grep the text (Batch V 1.4).
denials="$(cat "$out" "$err" 2>/dev/null | grep -c 'auto-rejecting' || true)"
# Claude Code reports denied tool calls as system events (subtype permission_denied) in the stream.
if [ "$tool" = claude ]; then
  cc_denials="$(jq -s '[.[]|select(.type=="system" and .subtype=="permission_denied")]|length' "$out" 2>/dev/null || echo 0)"
  denials=$((denials + cc_denials))
fi

# --- validity -------------------------------------------------------------------

# Every string in every tool input (paths, commands, patterns).
strings_file="$(mktemp)"
trap 'rm -f "$strings_file"' EXIT
jq -r '.input|..|strings' "$tools_log" >"$strings_file" 2>/dev/null || true

reasons=()
[ "$rc" -eq 0 ] || reasons+=("tool exit $rc")
[ -s "$tools_log" ] || reasons+=("empty tool log")
grep -qE 'ai/evals/' "$strings_file" && reasons+=("read of ai/evals/") || true
grep -qiE 'truth' "$strings_file" && reasons+=("read of *truth.md") || true
# Only the task file this run's prompt passed may be read (empty = none passed).
passed_task=""
[ "$task_passed" -eq 1 ] && passed_task="$task_path"
task_violations="$(task_file_violations "$fx" "$tools_log" "$passed_task" 2>/dev/null || true)"
[ -z "$task_violations" ] || reasons+=("read of an unpassed task.md")
# Any nitpick skill path must be inside this fixture's project-level arm copy.
skill_violations="$(skill_path_violations "$fx" "$tools_log" 2>/dev/null || true)"
[ -z "$skill_violations" ] || reasons+=("skill base dir is not the arm dir")
valid=true
reasons_json='[]'
if [ "${#reasons[@]}" -gt 0 ]; then
  valid=false
  reasons_json="$(printf '%s\n' "${reasons[@]}" | jq -R . | jq -s .)"
fi

# --- usage file + ledger ----------------------------------------------------------

jq -n \
  --arg run_id "$run_id" --arg scenario "$scenario" --arg variant "$variant" --arg prompt "${prompt_name:-default}" --arg arm "$arm" \
  --arg tool "$tool" --arg model "$model" --arg effort "$effort" --argjson repeat "$repeat" \
  --arg arm_dir "$arm_dir" --arg fixture "$fx" --arg upstream "$upstream_model" \
  --argjson tokens "$tokens" --argjson denials "$denials" --argjson exit_code "$rc" \
  --argjson effort_verified "$effort_verified" --argjson valid "$valid" --argjson reasons "$reasons_json" \
  '{run_id:$run_id, scenario:$scenario, variant:$variant, prompt:$prompt, arm:$arm, tool:$tool, model:$model,
    effort:$effort, effort_verified:$effort_verified, repeat:$repeat, arm_dir:$arm_dir, fixture:$fixture, upstream_model:$upstream,
    tokens:($tokens + {total_io:(($tokens.input // 0) + ($tokens.output // 0))}),
    ask_denials:$denials, exit_code:$exit_code, valid:$valid, invalid_reasons:$reasons}' >"$usage_file"

ledger="$AB_DIR/run-ledger.md"
if [ ! -f "$ledger" ]; then
  {
    echo "# nitpick A/B run ledger"
    echo
    echo "| # | run id | scenario | prompt | arm | tool | model | effort | rep | valid | input | output | ask denials |"
    echo "|---|---|---|---|---|---|---|---|---|---|---|---|---|"
  } >"$ledger"
fi
count="$(grep -c '^| [0-9]' "$ledger" || true)"
count=$((count + 1))
printf '| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |\n' \
  "$count" "$run_id" "$scenario${variant:+-$variant}" "${prompt_name:-default}" "$arm" "$tool" "$model" "$effort$effort_note" "$repeat" \
  "$([ "$valid" = true ] && echo yes || echo "NO: $(IFS=';'; echo "${reasons[*]}")")" \
  "$(jq -r '.input // 0' <<<"$tokens")" "$(jq -r '.output // 0' <<<"$tokens")" "$denials" >>"$ledger"

echo "run #$count $run_id valid=$valid tokens=$(jq -c . <<<"$tokens") ask_denials=$denials report=$report"
if [ "$valid" != true ]; then
  echo "INVALID (${reasons[*]}): repeat this cell" >&2
  exit 3
fi
