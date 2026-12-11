#!/usr/bin/env bash
# Sandbox test for ai/bin/ai-stack: temp git repos per case, detection via --files, --base, stdin and --table.
# Usage: ai-stack.sh   (run it under `bash` and `/bin/bash`; the tool runs under the same shell)
# The real ~ and the real repo are never touched. Prints "PASS|FAIL <case>" plus one line per failed assertion;
# exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
STACK="$AI_DIR/bin/ai-stack"
TAB=$(printf '\t')

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/ai-stack-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

fails=0
case_fails=0
case_no=0
REPO="" OUT="" RC=0

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

assert_out() { # expected-output label   (exact match of the whole output)
  [[ "$OUT" == "$1" ]] || fail "$2: expected '$1', got '$OUT'"
}

assert_rc() { # expected label
  [[ "$RC" == "$1" ]] || fail "$2: expected exit $1, got $RC; output: $OUT"
}

# new_repo [--commit]: empty git repo in the sandbox, cwd inside it
new_repo() {
  case_no=$((case_no + 1))
  REPO="$TMP_ROOT/case$case_no"
  mkdir -p "$REPO"
  cd "$REPO" || exit 1
  git init -q . || exit 1
  git config user.email t@example.com
  git config user.name test
}

touch_file() { # path...   creates parent dirs
  local f
  for f in "$@"; do
    mkdir -p "$(dirname "$f")"
    : >"$f"
  done
}

commit_all() {
  git add -A && git commit -q -m c
}

# stack [args...]: runs the tool with the shell this test runs under
stack() {
  OUT=$("$BASH" "$STACK" "$@" 2>&1)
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

case_maven() {
  new_repo
  touch_file pom.xml src/main/java/A.java
  stack --files src/main/java/A.java
  assert_rc 0 "maven"
  assert_out "jvm${TAB}pom.xml
  src/main/java/A.java" "maven"
}

case_gradle_kotlin() {
  new_repo
  touch_file build.gradle.kts src/main/kotlin/A.kt
  stack --files src/main/kotlin/A.kt
  assert_out "jvm${TAB}build.gradle.kts
  src/main/kotlin/A.kt" "kotlin gradle"
}

case_node() {
  new_repo
  touch_file package.json src/app.ts
  stack --files src/app.ts
  assert_out "node${TAB}package.json
  src/app.ts" "node"
}

case_rust() {
  new_repo
  touch_file Cargo.toml src/main.rs
  stack --files src/main.rs
  assert_out "rust${TAB}Cargo.toml
  src/main.rs" "rust"
}

case_go() {
  new_repo
  touch_file go.mod cmd/main.go
  stack --files cmd/main.go
  assert_out "go${TAB}go.mod
  cmd/main.go" "go"
}

case_monorepo() {
  new_repo
  touch_file backend/pom.xml backend/src/B.java frontend/package.json frontend/src/f.tsx
  stack --files frontend/src/f.tsx backend/src/B.java
  assert_out "jvm${TAB}backend/pom.xml
  backend/src/B.java
node${TAB}frontend/package.json
  frontend/src/f.tsx" "monorepo: one line per stack, table order"
}

case_nearest_build_file() {
  new_repo
  touch_file package.json packages/ui/package.json packages/ui/src/x.js packages/ui/pom.xml
  stack --files packages/ui/src/x.js
  assert_out "node${TAB}packages/ui/package.json
  packages/ui/src/x.js" "nearest build file wins over the root one"
}

case_python_only() {
  new_repo
  touch_file app.py requirements.txt
  stack --files app.py
  assert_rc 0 "python only"
  assert_out "none" "python only"
}

case_source_without_build_file() {
  new_repo
  touch_file src/A.java
  stack --files src/A.java
  assert_out "none" "source without any build file"
}

case_kts_under_gradle() {
  new_repo
  touch_file settings.gradle.kts tools/deploy.kts
  stack --files tools/deploy.kts
  assert_out "jvm${TAB}settings.gradle.kts
  tools/deploy.kts" ".kts under a Gradle root"
}

case_kts_outside_gradle() {
  new_repo
  touch_file pom.xml scripts/run.kts
  stack --files scripts/run.kts
  assert_out "none" ".kts under Maven only is not jvm"
}

case_build_file_itself() {
  new_repo
  touch_file go.mod
  stack --files go.mod
  assert_out "go${TAB}go.mod
  go.mod" "a changed build file counts"
}

case_spaces() {
  new_repo
  touch_file "my app/pom.xml" "my app/src/My Class.java"
  stack --files "my app/src/My Class.java"
  assert_out "jvm${TAB}my app/pom.xml
  my app/src/My Class.java" "paths with spaces"
}

case_no_commits() {
  new_repo
  touch_file Cargo.toml src/lib.rs
  stack --files src/lib.rs
  assert_rc 0 "repo without commits"
  assert_out "rust${TAB}Cargo.toml
  src/lib.rs" "repo without commits"
}

case_stdin() {
  new_repo
  touch_file pom.xml "a b/Q.java"
  OUT=$(printf '%s\n' "a b/Q.java" "notes.txt" | "$BASH" "$STACK" 2>&1)
  RC=$?
  assert_out "jvm${TAB}pom.xml" "stdin (no matched files listed)"
}

case_base() {
  new_repo
  touch_file pom.xml backend/A.java web/package.json
  commit_all
  git tag base
  echo x >backend/A.java
  commit_all
  touch_file web/new.ts
  stack --base base
  assert_rc 0 "--base"
  assert_out "jvm${TAB}pom.xml
node${TAB}web/package.json" "--base: committed change plus untracked file"
}

case_base_none() {
  new_repo
  touch_file pom.xml notes.txt
  commit_all
  git tag base
  echo x >notes.txt
  stack --base base
  assert_out "none" "--base with only unknown files"
}

case_base_bad_rev() {
  new_repo
  touch_file pom.xml
  commit_all
  stack --base nonexistent-rev
  assert_rc 1 "unknown rev"
}

case_table() {
  new_repo
  stack --table
  assert_rc 0 "--table"
  local gradle="build.gradle,build.gradle.kts,settings.gradle,settings.gradle.kts"
  assert_out "jvm${TAB}pom.xml,${gradle}${TAB}.java,.kt,.kts,.groovy
node${TAB}package.json${TAB}.ts,.tsx,.js,.jsx,.mjs,.cjs,.mts,.cts
go${TAB}go.mod${TAB}.go
rust${TAB}Cargo.toml${TAB}.rs" "--table"
}

case_help_and_usage() {
  new_repo
  stack --help
  assert_rc 0 "--help"
  [[ "$OUT" == *"--base"* && "$OUT" == *"--files"* && "$OUT" == *"--table"* && "$OUT" == *"stdin"* ]] ||
    fail "--help must document --base, --files, --table and stdin: $OUT"
  stack --bogus
  assert_rc 2 "unknown option"
}

run_case "maven" case_maven
run_case "kotlin gradle" case_gradle_kotlin
run_case "node" case_node
run_case "rust" case_rust
run_case "go" case_go
run_case "monorepo" case_monorepo
run_case "nearest build file" case_nearest_build_file
run_case "python only is none" case_python_only
run_case "source without build file is none" case_source_without_build_file
run_case ".kts under gradle" case_kts_under_gradle
run_case ".kts outside gradle" case_kts_outside_gradle
run_case "build file itself" case_build_file_itself
run_case "paths with spaces" case_spaces
run_case "repo without commits" case_no_commits
run_case "stdin" case_stdin
run_case "--base" case_base
run_case "--base none" case_base_none
run_case "--base bad rev" case_base_bad_rev
run_case "--table" case_table
run_case "--help and usage" case_help_and_usage

cd / || exit 1
[[ $fails -eq 0 ]] || exit 1
