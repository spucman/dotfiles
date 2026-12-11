#!/usr/bin/env bash
# Dev entry point: lint, static checks, syntax/shellcheck, JSON parse and every self-test of this repo's AI setup.
# Usage: check.sh [--quick] [--strict] [-j N]
#   --quick   bash from PATH only, skips the slow ai/evals/nitpick/test-static.sh
#   --strict  a SKIP of a tool step (python3, jq, shellcheck not installed) becomes a FAIL
#   -j N      run up to N steps at once, default 4; runs from any cwd
# Env: TEST_STATIC_JOBS  parallel cases inside test-static.sh (default 2, or 1 when -j >= 8, so the heavy steps do
#                        not stack parallelism); AI_CHECK_STEPS  space-separated subset of
#                        "lint static syntax json selftests generator" (default: all; for the self-test of check.sh).
# Steps run as background jobs with per-step logs; results print in a fixed order afterwards, so output is
# deterministic. Prints `OK|FAIL|SKIP <step>` per step and a summary; exits 1 if any step FAILs.
# Self-tests use sandbox HOMEs. Shell-semantics self-tests run under bash and /bin/bash (full mode); pure jq/python
# ones (jsonc, lint-ai) run once.
set -uo pipefail
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lib/portable.sh
source "$SCRIPT_DIR/lib/portable.sh"
# shellcheck source=lib/jsonc.sh
source "$SCRIPT_DIR/lib/jsonc.sh"
REPO="$(resolve_path "$SCRIPT_DIR/..")"
QUICK=0
STRICT=0
JOBS=4
PIDS=()
STEPS="${AI_CHECK_STEPS:-lint static syntax json selftests generator}"
N_OK=0
N_FAIL=0
N_SKIP=0
# registered steps, in print order: JOB_NAME/JOB_CMD (US-separated argv; empty = pre-resolved skip) / JOB_HEAVY
JOB_NAME=()
JOB_CMD=()
JOB_HEAVY=()
JOB_SKIP=()
JOB_REQUIRED=()
BASH_FILES=()
PY_FILES=()
SHELLS=(bash)

usage() {
  echo "usage: $(basename "$0") [--quick] [--strict] [-j N]" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --quick) QUICK=1 ;;
    --strict) STRICT=1 ;;
    -j)
      [[ $# -ge 2 ]] || usage
      JOBS="$2"
      shift
      ;;
    -j[0-9]*) JOBS="${1#-j}" ;;
    *) usage ;;
  esac
  shift
done
case "$JOBS" in '' | *[!0-9]* | 0) usage ;; esac

cd "$REPO" || exit 1
TMP="$(mktemp -d "${TMPDIR:-/tmp}/ai-check.XXXXXX")" || exit 1
# Ctrl-C / TERM: stop the background steps (and their children) before cleaning up
on_signal() {
  local p

  for p in ${PIDS[@]+"${PIDS[@]}"}; do
    pkill -TERM -P "$p" 2>/dev/null
    kill -TERM "$p" 2>/dev/null
  done
  rm -rf "$TMP"
  exit 130
}
trap 'rm -rf "$TMP"' EXIT
trap on_signal INT TERM

# one pass at most keeps the nested test-static from stacking parallelism on top of -j
if [[ -z "${TEST_STATIC_JOBS:-}" ]]; then
  if [[ $JOBS -ge 8 ]]; then TEST_STATIC_JOBS=1; else TEST_STATIC_JOBS=2; fi
fi
export TEST_STATIC_JOBS

# run_step <name> <command...>: registers a step; it runs later (execute_jobs), OK or FAIL by exit code.
# run_heavy_step: same, but started first so the slow steps overlap the rest.
run_step() {
  add_job 0 "$@"
}

run_heavy_step() {
  add_job 1 "$@"
}

add_job() { # <heavy 0|1> <name> <command...>
  local heavy="$1" name="$2" cmd

  shift 2
  cmd="$(printf '%s\037' "$@")"
  JOB_NAME+=("$name")
  JOB_CMD+=("$cmd")
  JOB_HEAVY+=("$heavy")
  JOB_SKIP+=("")
  JOB_REQUIRED+=("")
}

skip_step() { # <name> <reason> [required]: "required" marks a tool step that --strict turns into a FAIL
  JOB_NAME+=("$1")
  JOB_REQUIRED+=("${3:-}")
  JOB_CMD+=("")
  JOB_HEAVY+=(0)
  JOB_SKIP+=("$2")
}

# job_body <index>: runs one registered step in the background; writes $TMP/job.N.{log,rc,secs}
job_body() {
  local i="$1" start="$SECONDS" rc=0
  local -a argv

  IFS=$'\037' read -r -a argv <<<"${JOB_CMD[$i]}"
  "${argv[@]}" >"$TMP/job.$i.log" 2>&1 || rc=$?
  echo "$((SECONDS - start))" >"$TMP/job.$i.secs"
  echo "$rc" >"$TMP/job.$i.rc"
}

# execute_jobs: starts heavy steps first, at most JOBS at a time, and waits for all of them
execute_jobs() {
  local pass i n=${#JOB_NAME[@]} running=0 p

  for pass in 1 0; do
    for ((i = 0; i < n; i++)); do
      [[ -n "${JOB_CMD[$i]}" && "${JOB_HEAVY[$i]}" -eq "$pass" ]] || continue
      while [[ $running -ge $JOBS ]]; do
        running=0
        for p in ${PIDS[@]+"${PIDS[@]}"}; do
          if kill -0 "$p" 2>/dev/null; then running=$((running + 1)); fi
        done
        [[ $running -lt $JOBS ]] || sleep 0.2
      done
      job_body "$i" &
      PIDS+=("$!")
      running=$((running + 1))
    done
  done
  wait
}

# report_jobs: prints every step in registration order and counts the results
report_jobs() {
  local i n=${#JOB_NAME[@]} rc

  for ((i = 0; i < n; i++)); do
    if [[ -z "${JOB_CMD[$i]}" && $STRICT -eq 1 && -n "${JOB_REQUIRED[$i]}" ]]; then
      N_FAIL=$((N_FAIL + 1))
      echo "FAIL ${JOB_NAME[$i]}: ${JOB_SKIP[$i]} (--strict)"
      continue
    fi
    if [[ -z "${JOB_CMD[$i]}" ]]; then
      N_SKIP=$((N_SKIP + 1))
      echo "SKIP ${JOB_NAME[$i]}: ${JOB_SKIP[$i]}"
      continue
    fi
    rc="$(cat "$TMP/job.$i.rc" 2>/dev/null || echo 1)"
    if [[ "$rc" -eq 0 ]]; then
      N_OK=$((N_OK + 1))
      echo "OK   ${JOB_NAME[$i]} ($(cat "$TMP/job.$i.secs" 2>/dev/null || echo 0)s)"
    else
      N_FAIL=$((N_FAIL + 1))
      echo "FAIL ${JOB_NAME[$i]} ($(cat "$TMP/job.$i.secs" 2>/dev/null || echo 0)s)"
      tail -n 40 "$TMP/job.$i.log" 2>/dev/null | sed 's/^/     | /'
    fi
  done
}

# --- file discovery (shebang based, no mapfile) ---

collect_scripts() {
  local f first

  while IFS= read -r f; do
    first="$(head -n 1 "$f")"
    case "$first" in
      *python*) PY_FILES+=("$f") ;;
      *bash* | *"/sh"* | *"env sh"*) BASH_FILES+=("$f") ;;
      *)
        [[ "$f" == *.py ]] && PY_FILES+=("$f")
        [[ "$f" == *.sh ]] && BASH_FILES+=("$f")
        ;;
    esac
  done < <(find ai config/claude scripts tests -type f -not -path '*/scenarios/*' -not -path '*/node_modules/*' \
    \( -name '*.sh' -o -name '*.py' -o -path 'ai/bin/*' -o -path 'scripts/*' \) | sort)
  return 0
}

# which shells to run tests under: bash from PATH and /bin/bash (macOS 3.2), once each; --quick: PATH bash only
collect_shells() {
  [[ $QUICK -eq 0 ]] || return 0
  if [[ -x /bin/bash ]]; then
    if [[ "$(resolve_path "$(command -v bash)")" != "$(resolve_path /bin/bash)" ]]; then
      SHELLS+=(/bin/bash)
    fi
  fi
}

# --- step bodies ---

syntax_check() { # <shell>
  local f rc=0

  for f in ${BASH_FILES[@]+"${BASH_FILES[@]}"}; do
    "$1" -n "$f" || rc=1
  done
  return $rc
}

# compile() in memory: no __pycache__; shell scripts carrying a `<<'PY'` heredoc get their embedded program compiled
python_check() {
  local f rc=0

  for f in ${PY_FILES[@]+"${PY_FILES[@]}"}; do
    python3 -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' "$f" || rc=1
  done
  for f in ${BASH_FILES[@]+"${BASH_FILES[@]}"}; do
    grep -q "<<'PY'" "$f" || continue
    awk "/^PY\$/{p=0} p{print} /<<'PY'\$/{p=1}" "$f" >"$TMP/embedded.py"
    python3 -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[2], "exec")' "$TMP/embedded.py" "$f" || rc=1
  done
  return $rc
}

json_check() {
  local rc=0 f

  jq -e . config/claude/settings.json >/dev/null || rc=1
  for f in config/opencode/opencode.jsonc config/opencode/cli.json; do
    jsonc_strip <"$f" | jq -e . >/dev/null || { echo "does not parse: $f"; rc=1; }
  done
  return $rc
}

# --- steps ---

step_lint() {
  if command -v python3 >/dev/null 2>&1; then
    run_step "lint-ai" python3 ai/lib/lint-ai.py
  else
    skip_step "lint-ai" "python3 not installed (dev only); install python3 to lint ai/" required
  fi
}

step_static() {
  run_step "static-checks" bash ai/evals/nitpick/static-checks.sh
  if [[ $QUICK -eq 1 ]]; then
    skip_step "test-static" "--quick"
  else
    run_heavy_step "test-static" bash ai/evals/nitpick/test-static.sh
  fi
}

step_syntax() {
  local sh

  collect_scripts
  for sh in "${SHELLS[@]}"; do
    run_step "bash-n [$sh] (${#BASH_FILES[@]} files)" syntax_check "$sh"
  done
  if command -v shellcheck >/dev/null 2>&1; then
    run_step "shellcheck" shellcheck -x ${BASH_FILES[@]+"${BASH_FILES[@]}"}
  else
    skip_step "shellcheck" "not installed (brew install shellcheck / apt install shellcheck)" required
  fi
  if command -v python3 >/dev/null 2>&1; then
    run_step "py-compile (${#PY_FILES[@]} files)" python_check
  else
    skip_step "py-compile" "python3 not installed" required
  fi
}

step_json() {
  if command -v jq >/dev/null 2>&1; then
    run_step "json-parse" json_check
  else
    skip_step "json-parse" "jq not installed (required)" required
  fi
}

# pure jq/python self-tests: the shell only launches them, so one run is enough
runs_once() { # <test path>
  case "$1" in
    ai/tests/lib/jsonc/* | ai/tests/lib/lint-ai/*) return 0 ;;
  esac
  return 1
}

step_selftests() {
  local t sh found=0

  for t in ai/tests/bin/*.sh ai/tests/lib/*/test-*.sh ai/tests/hooks/test-*.sh tests/*/test-*.sh; do
    [[ -f "$t" ]] || continue
    found=1
    for sh in "${SHELLS[@]}"; do
      run_heavy_step "selftest $t [$sh]" "$sh" "$t"
      runs_once "$t" && break
    done
  done
  [[ $found -eq 1 ]] || skip_step "selftests" "none found"
}

# render ai/agents into a temp dir, validate every output, then --check must agree; $HOME/.claude/agents is the
# business of ai-doctor, not of this step
generator_render() {
  local gen="ai/lib/gen-claude-agents.sh" out="$TMP/generated-agents" f name rc=0

  # the generator refuses guarded agents unless the guard hook is executable under $HOME: render under a stub HOME
  mkdir -p "$TMP/render-home/.claude/hooks"
  printf '#!/bin/sh\nexit 0\n' >"$TMP/render-home/.claude/hooks/agent-write-guard.sh"
  chmod +x "$TMP/render-home/.claude/hooks/agent-write-guard.sh"
  HOME="$TMP/render-home" bash "$gen" ai/agents "$out" >/dev/null || return 1
  for f in "$out"/*.md; do
    name="$(basename "$f" .md)"
    python3 -I - "$f" "$name" <<'PY'
import sys
path, name = sys.argv[1], sys.argv[2]
lines = open(path, encoding='utf-8').read().split('\n')
errors = []
if lines[0] != '---' or '---' not in lines[1:]:
    errors.append('frontmatter does not parse')
else:
    front = lines[1:lines.index('---', 1)]
    if not front or not front[0].startswith('# GENERATED by ai/lib/gen-claude-agents.sh'):
        errors.append('GENERATED marker missing')
    if 'name: ' + name not in front:
        errors.append('name != filename')
    for bad in ('mode:', 'permissions:', 'tools:'):
        if any(l.startswith(bad) for l in front):
            errors.append('forbidden key ' + bad)
    if any('claude-agent/' in l for l in front):
        errors.append('claude-agent/ left in frontmatter')
for e in errors:
    print('%s: %s' % (path, e))
sys.exit(1 if errors else 0)
PY
    [[ $? -eq 0 ]] || rc=1
  done
  [[ $rc -eq 0 ]] || return 1
  bash "$gen" --check ai/agents "$out"
}

step_generator() {
  if [[ ! -f ai/lib/gen-claude-agents.sh ]]; then
    skip_step "generator-render" "ai/lib/gen-claude-agents.sh not present"
  elif command -v python3 >/dev/null 2>&1; then
    run_step "generator-render" generator_render
  else
    skip_step "generator-render" "python3 not installed" required
  fi
}

want_step() { [[ " $STEPS " == *" $1 "* ]]; }

collect_shells
want_step lint && step_lint
want_step static && step_static
want_step syntax && step_syntax
want_step json && step_json
want_step selftests && step_selftests
want_step generator && step_generator
execute_jobs
report_jobs

echo "---"
echo "summary: $N_OK ok, $N_FAIL fail, $N_SKIP skip"
[[ $N_FAIL -eq 0 ]]
