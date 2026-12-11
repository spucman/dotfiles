#!/usr/bin/env bash
# Sandbox test for ai/bin/ai-fingerprint: this repo (runtime) and nitpick scenario fixtures copied into temp git repos.
# Usage: ai-fingerprint.sh   (run it under `bash` and `/bin/bash`; the tool runs under the same shell)
# The real ~ and the real repo are only read. Prints "PASS|FAIL <case>" plus one line per failed assertion;
# exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
FP="$AI_DIR/bin/ai-fingerprint"
SCEN="$AI_DIR/evals/nitpick/scenarios"

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/ai-fingerprint-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

fails=0
case_fails=0
OUT="" RC=0

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

assert_has() { # substring label
  [[ "$OUT" == *"$1"* ]] || fail "$2: expected output to contain '$1', got '$OUT'"
}

assert_lacks() { # substring label
  [[ "$OUT" != *"$1"* ]] || fail "$2: expected output without '$1', got '$OUT'"
}

# fingerprint args...: runs the tool with the shell this test runs under
fingerprint() {
  OUT=$("$BASH" "$FP" "$@" 2>&1)
  RC=$?
  [[ $RC -eq 0 ]] || fail "exit $RC: $OUT"
}

# fixture <name>: scenario base + change overlaid into a fresh committed git repo; cwd is the repo
fixture() {
  local dir="$TMP_ROOT/$1"

  if [[ -d "$dir" ]]; then
    cd "$dir" || exit 1
    return 0
  fi
  mkdir -p "$dir"
  cp -R "$SCEN/$1/base/." "$dir/"
  cp -R "$SCEN/$1/change/." "$dir/"
  cd "$dir" || exit 1
  git init -q . || exit 1
  git add -A
  git -c user.email=t@example.com -c user.name=test commit -q -m c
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

case_headings() {
  cd "$AI_DIR/.." || exit 1
  fingerprint
  assert_has "## Languages" "headings"
  assert_has "## Stacks" "headings"
  assert_has "## Build and lint files" "headings"
  assert_has "## CI and infrastructure" "headings"
  assert_has "## Test directories" "headings"
  assert_has "## Convention files" "headings"
}

case_this_repo() {
  cd "$AI_DIR/.." || exit 1
  fingerprint
  assert_has "AGENTS.md" "this repo"
  assert_has "ai/AGENTS.md" "this repo"
  assert_has "ai/tests" "this repo test dir"
  assert_has " shell" "this repo language"
}

case_runtime() {
  local start end
  cd "$AI_DIR/.." || exit 1
  start=$(date +%s)
  fingerprint >/dev/null
  end=$(date +%s)
  # whole-second clock (portable): <2 s means at most a 2 s delta
  [[ $((end - start)) -le 2 ]] || fail "runtime $((end - start)) s"
  # a finer check: 5 runs must stay below 10 s
  start=$(date +%s)
  fingerprint >/dev/null
  fingerprint >/dev/null
  fingerprint >/dev/null
  fingerprint >/dev/null
  fingerprint >/dev/null
  end=$(date +%s)
  [[ $((end - start)) -lt 10 ]] || fail "5 runs took $((end - start)) s"
}

case_maven() {
  fixture jvm-maven
  fingerprint
  assert_has "pom.xml" "jvm-maven"
  assert_has "jvm" "jvm-maven stack"
  assert_has " java" "jvm-maven language"
  assert_has "src/test" "jvm-maven test dir"
}

case_gradle() {
  fixture jvm-gradle
  fingerprint
  assert_has "build.gradle.kts" "jvm-gradle"
  assert_has "settings.gradle.kts" "jvm-gradle"
}

case_node() {
  fixture node-decoy
  fingerprint
  assert_has "package.json" "node-decoy"
  assert_has "tsconfig.json" "node-decoy"
  assert_has "REVIEW.md" "node-decoy convention file"
  assert_has "node" "node-decoy stack"
}

case_ops() {
  fixture ops
  fingerprint
  assert_has ".github/workflows/ci.yml" "ops CI"
  assert_has "requirements.txt" "ops"
  assert_lacks "pom.xml" "ops has no pom"
}

case_path_arg() {
  fixture jvm-maven
  cd "$TMP_ROOT" || exit 1
  fingerprint "$TMP_ROOT/jvm-maven"
  assert_has "pom.xml" "path argument"
}

case_non_git() {
  local dir="$TMP_ROOT/plain"

  mkdir -p "$dir/src" "$dir/test"
  : >"$dir/test/a_test.rs"
  : >"$dir/Cargo.toml"
  : >"$dir/src/main.rs"
  : >"$dir/AGENTS.md"
  cd "$dir" || exit 1
  fingerprint
  assert_has "Cargo.toml" "non-git"
  assert_has " rust" "non-git language"
  assert_has "AGENTS.md" "non-git"
  assert_has "test" "non-git test dir"
}

case_conventions() {
  local dir="$TMP_ROOT/conv"

  mkdir -p "$dir"
  cd "$dir" || exit 1
  git init -q .
  : >CLAUDE.md
  : >CONTRIBUTING.md
  : >CODING-STANDARDS.md
  : >.gitmessage
  : >commitlint.config.js
  : >.editorconfig
  : >Dockerfile
  : >main.tf
  git add -A
  fingerprint
  assert_has "CLAUDE.md" "conventions"
  assert_has "CONTRIBUTING.md" "conventions"
  assert_has "CODING-STANDARDS.md" "conventions"
  assert_has ".gitmessage" "conventions"
  assert_has "commitlint.config.js" "conventions"
  assert_has ".editorconfig" "lint"
  assert_has "Dockerfile" "infra"
  assert_has "main.tf" "infra"
}

case_help_and_bad_path() {
  cd "$TMP_ROOT" || exit 1
  OUT=$("$BASH" "$FP" --help 2>&1)
  RC=$?
  [[ $RC -eq 0 && "$OUT" == *"usage: ai-fingerprint"* ]] || fail "--help: rc $RC: $OUT"
  OUT=$("$BASH" "$FP" "$TMP_ROOT/does-not-exist" 2>&1)
  RC=$?
  [[ $RC -eq 2 ]] || fail "bad path: expected exit 2, got $RC: $OUT"
}

run_case "section headings" case_headings
run_case "this repo" case_this_repo
run_case "runtime under 2 s" case_runtime
run_case "fixture jvm-maven" case_maven
run_case "fixture jvm-gradle" case_gradle
run_case "fixture node-decoy" case_node
run_case "fixture ops" case_ops
run_case "path argument" case_path_arg
run_case "outside git" case_non_git
run_case "convention, lint and infra files" case_conventions
run_case "--help and bad path" case_help_and_bad_path

cd / || exit 1
[[ $fails -eq 0 ]] || exit 1
