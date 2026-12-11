#!/usr/bin/env bash
# Sandbox test for ai/bin/ai-pipeline: temp git repos per case; init, paths and tasks-lint fixtures.
# Usage: ai-pipeline.sh   (run it under `bash` and `/bin/bash`; the tool runs under the same shell)
# The real ~ and the real repo are never touched. Prints "PASS|FAIL <case>" plus one line per failed assertion;
# exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
PIPELINE="$AI_DIR/bin/ai-pipeline"

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/ai-pipeline-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

fails=0
case_fails=0
case_no=0
OUT="" RC=0

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

assert_rc() { # expected label
  [[ "$RC" == "$1" ]] || fail "$2: expected exit $1, got $RC; output: $OUT"
}

assert_contains() { # needle label
  [[ "$OUT" == *"$1"* ]] || fail "$2: expected output to contain '$1', got '$OUT'"
}

# new_repo: git repo in the sandbox, cwd inside it
new_repo() {
  case_no=$((case_no + 1))
  cd "$TMP_ROOT" || exit 1
  mkdir -p "case$case_no" && cd "case$case_no" || exit 1
  git init -q . || exit 1
  git config user.email t@example.com
  git config user.name test
}

commit_one() {
  : >f.txt
  git add -A && git commit -q -m c
}

# pipeline [args...]: runs the tool with the shell this test runs under
pipeline() {
  OUT=$("$BASH" "$PIPELINE" "$@" 2>&1)
  RC=$?
}

run_case() { # name function
  case_fails=0
  "$2"
  if [[ $case_fails -eq 0 ]]; then
    echo "PASS $1"
  else
    echo "FAIL $1"
    fails=$((fails + 1))
  fi
}

snapshot() { find .tmp 2>/dev/null | sort; }

# fixtures for tasks-lint ---------------------------------------------------------------------------------------

# subtask <id> <agent> <file>...   writes a valid subtask file into $TD
subtask() {
  local id="$1" agent="$2" f
  shift 2
  {
    echo "agent: $agent"
    echo "files:"
    for f in "$@"; do echo "  - $f"; done
    echo "goal: |"
    echo "  Do the thing."
    echo "criteria:"
    echo "  - it works"
  } >"$TD/subtask_$id.yaml"
}

# new_tasks_dir: sets TD to .tmp/tasks/feat in a fresh repo
new_tasks_dir() {
  new_repo
  TD=".tmp/tasks/feat"
  mkdir -p "$TD"
}

# tasks_header: starts tasks.yaml
tasks_header() {
  printf 'feature: feat\nplan_ref: .tmp/plan/p.md\ncreated: 2026-11-29T00:00:00Z\nbatches:\n' >"$TD/tasks.yaml"
}

# batch <n>: appends a batch heading;  task <id> <agent> <depends_on-inline-list>: appends a task
batch() { printf '  - batch: %s\n    tasks:\n' "$1" >>"$TD/tasks.yaml"; }
task() {
  printf '      - id: "%s"\n        agent: %s\n        depends_on: %s\n        status: pending\n' \
    "$1" "$2" "$3" >>"$TD/tasks.yaml"
}

# valid_set: two batches, three tasks, disjoint files
valid_set() {
  new_tasks_dir
  tasks_header
  batch 1
  task 01 coder "[]"
  task 02 coder "[]"
  batch 2
  task 03 coder '["01", "02"]'
  subtask 01 coder a.sh
  subtask 02 coder b.sh
  subtask 03 coder c.sh
}

# cases ---------------------------------------------------------------------------------------------------------

case_init_idempotent() {
  local first before after head
  new_repo
  commit_one
  head=$(git rev-parse HEAD)
  pipeline init my-feature
  assert_rc 0 "init"
  first="$OUT"
  assert_contains "feature: my-feature" "init feature"
  assert_contains "base_commit: $head" "init base_commit"
  [[ -d .tmp/reports && -d .tmp/plan && -d .tmp/tasks/my-feature ]] || fail "init: dirs missing"
  before=$(snapshot)
  pipeline init my-feature
  after=$(snapshot)
  assert_rc 0 "init again"
  [[ "$OUT" == "$first" ]] || fail "init again: output changed: '$OUT' vs '$first'"
  [[ "$before" == "$after" ]] || fail "init again: file tree changed"
}

case_init_empty_repo() {
  new_repo
  pipeline init feat
  assert_rc 0 "init empty repo"
  assert_contains "base_commit: none" "empty repo"
}

case_init_bad_feature() {
  new_repo
  pipeline init "../evil"
  assert_rc 2 "init bad feature"
  [[ ! -e .tmp/tasks ]] || fail "init bad feature: created dirs"
  pipeline init
  assert_rc 2 "init no feature"
}

case_paths_format() {
  local re='^\.tmp/reports/discover-scout-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}\.md$'
  new_repo
  pipeline paths scout
  assert_rc 0 "paths"
  [[ "$OUT" =~ $re ]] || fail "paths: '$OUT' does not match the scout report-name format"
  grep -qF 'discover-scout-{YYYY-MM-DD-HHmmss}.md' "$AI_DIR/agents/scout.md" ||
    fail "paths: scout.md no longer documents discover-scout-{YYYY-MM-DD-HHmmss}.md"
}

case_paths_analyst() {
  local re='^\.tmp/reports/research-analyst-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}\.md$'
  new_repo
  pipeline paths analyst
  assert_rc 0 "paths analyst"
  [[ "$OUT" =~ $re ]] || fail "paths: '$OUT' does not match the analyst report-name format"
  grep -qF 'research-analyst-{YYYY-MM-DD-HHmmss}.md' "$AI_DIR/agents/analyst.md" ||
    fail "paths: analyst.md no longer documents research-analyst-{YYYY-MM-DD-HHmmss}.md"
}

case_lint_trailing_whitespace() {
  valid_set
  printf 'agent: coder\nfiles:\n  - a.sh   \ngoal: x  \ncriteria:\n  - name: ok  \n    more: y\n' >"$TD/subtask_01.yaml"
  pipeline tasks-lint feat
  assert_rc 0 "trailing whitespace"
  [[ "$OUT" == "OK" ]] || fail "trailing whitespace: expected 'OK', got '$OUT'"
}

case_lint_unconsumed_lines() {
  valid_set
  printf 'agent: coder\nfiles:\n  - a.sh\ngoal: x\ncriteria:\n  - ok\n    stray: deeper\n' >"$TD/subtask_01.yaml"
  pipeline tasks-lint feat
  assert_rc 1 "unconsumed lines"
  assert_contains "FAIL parse" "unconsumed lines"
}

case_lint_wrapped_scalar() {
  valid_set
  printf 'agent: coder\nfiles:\n  - a.sh\ngoal: first part\n  second part\ncriteria:\n  - one\n    wrapped\n  - two\n' \
    >"$TD/subtask_01.yaml"
  pipeline tasks-lint feat
  assert_rc 0 "wrapped plain scalar"
  [[ "$OUT" == "OK" ]] || fail "wrapped plain scalar: expected 'OK', got '$OUT'"
}

case_paths_bad_agent() {
  new_repo
  pipeline paths "Bad Agent"
  assert_rc 2 "paths bad agent"
  pipeline paths
  assert_rc 2 "paths no agent"
}

case_lint_valid() {
  valid_set
  pipeline tasks-lint feat
  assert_rc 0 "valid"
  [[ "$OUT" == "OK" ]] || fail "valid: expected 'OK', got '$OUT'"
}

case_lint_five_in_batch() {
  new_tasks_dir
  tasks_header
  batch 1
  local i
  for i in 01 02 03 04 05; do
    task "$i" coder "[]"
    subtask "$i" coder "f$i.sh"
  done
  pipeline tasks-lint feat
  assert_rc 1 "five tasks"
  assert_contains "FAIL batch-size" "five tasks"
}

case_lint_shared_file() {
  valid_set
  subtask 02 coder a.sh
  pipeline tasks-lint feat
  assert_rc 1 "shared file"
  assert_contains "FAIL shared-file" "shared file"
}

case_lint_same_batch_dep() {
  new_tasks_dir
  tasks_header
  batch 1
  task 01 coder "[]"
  task 02 coder '["01"]'
  subtask 01 coder a.sh
  subtask 02 coder b.sh
  pipeline tasks-lint feat
  assert_rc 1 "same-batch dependency"
  assert_contains "FAIL dep-order" "same-batch dependency"
}

case_lint_cycle() {
  new_tasks_dir
  tasks_header
  batch 1
  task 01 coder '["02"]'
  batch 2
  task 02 coder '["01"]'
  subtask 01 coder a.sh
  subtask 02 coder b.sh
  pipeline tasks-lint feat
  assert_rc 1 "cycle"
  assert_contains "FAIL cycle" "cycle"
}

case_lint_missing_subtask() {
  valid_set
  rm "$TD/subtask_03.yaml"
  pipeline tasks-lint feat
  assert_rc 1 "missing subtask"
  assert_contains "FAIL missing-subtask" "missing subtask"
}

case_lint_orphan_subtask() {
  valid_set
  subtask 09 coder z.sh
  pipeline tasks-lint feat
  assert_rc 1 "orphan subtask"
  assert_contains "FAIL orphan-subtask" "orphan subtask"
}

case_lint_subtask_fields() {
  valid_set
  subtask 01 ruby a.sh
  pipeline tasks-lint feat
  assert_rc 1 "bad agent"
  assert_contains "FAIL subtask-agent" "bad agent"
  valid_set
  printf 'agent: coder\nfiles:\n  - a.sh\ngoal: x\n' >"$TD/subtask_01.yaml"
  pipeline tasks-lint feat
  assert_rc 1 "missing criteria"
  assert_contains "FAIL subtask-field" "missing criteria"
}

case_lint_status_key() {
  valid_set
  echo "status: pending" >>"$TD/subtask_01.yaml"
  pipeline tasks-lint feat
  assert_rc 1 "status key"
  assert_contains "FAIL subtask-status" "status key"
}

case_lint_plan_ref_quote() {
  valid_set
  echo 'plan_ref: .tmp/plan/p.md#Step 1: Foo' >>"$TD/subtask_01.yaml"
  pipeline tasks-lint feat
  assert_rc 1 "unquoted plan_ref"
  assert_contains "FAIL plan-ref-quote" "unquoted plan_ref"
  valid_set
  echo 'plan_ref: ".tmp/plan/p.md#Step 1: Foo"' >>"$TD/subtask_01.yaml"
  pipeline tasks-lint feat
  assert_rc 0 "quoted plan_ref"
}

case_lint_no_tasks_file() {
  new_repo
  pipeline tasks-lint nothing
  assert_rc 1 "no tasks.yaml"
  assert_contains "FAIL tasks-file" "no tasks.yaml"
}

case_lint_no_python() {
  local bindir
  valid_set
  bindir="$TMP_ROOT/nopy$case_no"
  mkdir -p "$bindir"
  # a PATH with the tools the script needs but no python3
  for t in git dirname readlink date mkdir cat sed tr; do
    ln -s "$(command -v "$t")" "$bindir/$t" 2>/dev/null
  done
  OUT=$(PATH="$bindir" "$BASH" "$PIPELINE" tasks-lint feat 2>&1)
  RC=$?
  assert_rc 0 "no python3"
  assert_contains "WARN tasks-lint skipped: python3 not installed" "no python3"
}

case_lint_this_repo() {
  local d="$REPO_ROOT/.tmp/tasks/ai-setup-phase2"
  [[ -f "$d/tasks.yaml" ]] || return 0
  cd "$REPO_ROOT" || exit 1
  pipeline tasks-lint ai-setup-phase2
  assert_rc 0 "repo phase2 tasks"
  [[ "$OUT" == "OK" ]] || fail "repo phase2 tasks: expected 'OK', got '$OUT'"
}

case_usage() {
  new_repo
  pipeline bogus
  assert_rc 2 "unknown subcommand"
  pipeline --help
  assert_rc 0 "help"
  assert_contains "usage: ai-pipeline" "help"
}

run_case "init is idempotent and prints base_commit" case_init_idempotent
run_case "init in an empty repo records base_commit none" case_init_empty_repo
run_case "init rejects bad feature names" case_init_bad_feature
run_case "paths matches the scout report-name format" case_paths_format
run_case "paths maps analyst to research-analyst-…" case_paths_analyst
run_case "paths rejects bad agent names" case_paths_bad_agent
run_case "tasks-lint: trailing whitespace is tolerated" case_lint_trailing_whitespace
run_case "tasks-lint: unconsumed lines fail as parse" case_lint_unconsumed_lines
run_case "tasks-lint: wrapped plain scalars are folded" case_lint_wrapped_scalar
run_case "tasks-lint: valid set is OK" case_lint_valid
run_case "tasks-lint: 5 tasks in a batch fail" case_lint_five_in_batch
run_case "tasks-lint: shared file in a batch fails" case_lint_shared_file
run_case "tasks-lint: dependency inside a batch fails" case_lint_same_batch_dep
run_case "tasks-lint: dependency cycle fails" case_lint_cycle
run_case "tasks-lint: missing subtask file fails" case_lint_missing_subtask
run_case "tasks-lint: orphan subtask file fails" case_lint_orphan_subtask
run_case "tasks-lint: subtask agent and required fields" case_lint_subtask_fields
run_case "tasks-lint: status key in subtask fails" case_lint_status_key
run_case "tasks-lint: plan_ref must be quoted" case_lint_plan_ref_quote
run_case "tasks-lint: missing tasks.yaml fails" case_lint_no_tasks_file
run_case "tasks-lint: no python3 degrades to WARN" case_lint_no_python
run_case "tasks-lint: this repo's phase2 task dir is OK" case_lint_this_repo
run_case "usage and unknown subcommand" case_usage

[[ $fails -eq 0 ]]
