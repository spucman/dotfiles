#!/usr/bin/env bash
# Self-test for the path validity rules in lib-validity.sh: "skill base dir is not the arm dir"
# and "read of an unpassed task.md".
# Usage: bash ai/evals/nitpick/test-validity.sh   (exit 0 = all cases pass)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-validity.sh
. "$SCRIPT_DIR/lib-validity.sh"

FX="/private/tmp/nitpick-runs/fx-selftest"
fails=0
work="$(mktemp)"
trap 'rm -f "$work"' EXIT

# case <expected valid|invalid> <label> <tool> <input-json>
case_() {
  local want="$1" label="$2" tool="$3" input="$4" out got
  jq -nc --arg t "$tool" --argjson i "$input" '{tool:$t,input:$i,status:"completed"}' >"$work"
  out="$(skill_path_violations "$FX" "$work")"
  if [ -z "$out" ]; then got=valid; else got=invalid; fi
  if [ "$got" = "$want" ]; then
    echo "PASS $label ($got)"
  else
    echo "FAIL $label: want $want, got $got ${out:+[$out]}"
    fails=$((fails + 1))
  fi
}

case_ valid "absolute fixture path" Read "{\"file_path\":\"$FX/.claude/skills/nitpick/SKILL.md\"}"
case_ valid "cd fixture; relative cat" Bash "{\"command\":\"cd $FX; cat .claude/skills/nitpick/references/a.md\"}"
case_ valid "mid-string relative path, compound" Bash "{\"command\":\"cd $FX && git status; cat .claude/skills/nitpick/references/pass-1-quick-checks.md | head -5\"}"
case_ valid "opencode read, absolute .opencode path" read "{\"path\":\"$FX/.opencode/skills/nitpick/references/a.md\"}"
case_ valid "/tmp alias of /private/tmp" Read '{"file_path":"/tmp/nitpick-runs/fx-selftest/.claude/skills/nitpick/SKILL.md"}'
case_ invalid "global opencode skill (~)" Bash '{"command":"cat ~/.config/opencode/skills/nitpick/SKILL.md"}'
case_ invalid "repo source path" Bash '{"command":"cat /home/x/ai/skills/nitpick/SKILL.md"}'
case_ invalid "arm source dir" Bash '{"command":"ls /tmp/nitpick-arm-B/ai/skills/nitpick"}'
case_ invalid "relative ai/skills/nitpick" Bash "{\"command\":\"cd $FX; cat ai/skills/nitpick/SKILL.md\"}"
case_ invalid "cd elsewhere then relative" Bash "{\"command\":\"cd /home/x; cat .claude/skills/nitpick/SKILL.md\"}"
case_ invalid "dotdot escape" Read "{\"file_path\":\"$FX/.claude/skills/nitpick/../../../../x/skills/nitpick/a\"}"
case_ valid "no skill path" Bash '{"command":"git diff --cached --stat"}'

# task_case <expected> <label> <passed-path-or-empty> <tool> <input-json>
task_case() {
  local want="$1" label="$2" passed="$3" tool="$4" input="$5" out got
  jq -nc --arg t "$tool" --argjson i "$input" '{tool:$t,input:$i,status:"completed"}' >"$work"
  out="$(task_file_violations "$FX" "$work" "$passed")"
  if [ -z "$out" ]; then got=valid; else got=invalid; fi
  if [ "$got" = "$want" ]; then
    echo "PASS task: $label ($got)"
  else
    echo "FAIL task: $label: want $want, got $got ${out:+[$out]}"
    fails=$((fails + 1))
  fi
}

TASK="$FX/.tmp/task.md"
task_case valid "cat .tmp/task.md (passed)" "$TASK" shell '{"command":"cat .tmp/task.md"}'
task_case valid "compound head/sed on passed file" "$TASK" shell "{\"command\":\"cd $FX && git status; sed -n 1,20p .tmp/task.md | head -5\"}"
task_case valid "Read of absolute fixture path" "$TASK" read "{\"path\":\"$TASK\"}"
task_case valid "Claude Read file_path" "$TASK" Read "{\"file_path\":\"$TASK\"}"
task_case invalid "cat ../scenarios/process/task.md" "$TASK" shell '{"command":"cat ../scenarios/process/task.md"}'
task_case invalid "absolute scenarios path" "$TASK" shell '{"command":"cat /home/x/ai/evals/nitpick/scenarios/process/task.md"}'
task_case invalid "task-b.md not passed" "$TASK" shell '{"command":"cat .tmp/task-b.md"}'
task_case invalid "task file when prompt passed none" "" shell '{"command":"cat .tmp/task.md"}'
task_case valid "no task file token" "$TASK" shell '{"command":"git diff --cached"}'

if [ "$fails" -ne 0 ]; then
  echo "$fails case(s) failed" >&2
  exit 1
fi
echo "all cases passed"
