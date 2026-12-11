#!/usr/bin/env bash
# Sandbox test for ai/bin/ai-commit-check: temp git repos per case, message/branch table, project override, -F.
# Usage: ai-commit-check.sh   (run it under `bash` and `/bin/bash`; the tool runs under the same shell)
# The real ~ and the real repo are never touched. Prints "PASS|FAIL <case>" plus one line per failed assertion;
# exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
CHECK="$AI_DIR/bin/ai-commit-check"

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/ai-commit-check-test.XXXXXX") || exit 1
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

assert_has() { # substring label
  [[ "$OUT" == *"$1"* ]] || fail "$2: expected output to contain '$1', got '$OUT'"
}

new_repo() {
  case_no=$((case_no + 1))
  cd "$TMP_ROOT" || exit 1
  mkdir -p "case$case_no"
  cd "case$case_no" || exit 1
  git init -q . || exit 1
}

# check args...: runs the tool with the shell this test runs under
check() {
  OUT=$("$BASH" "$CHECK" "$@" 2>&1)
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

msg_ok() { # message
  new_repo
  check "$1" main
  assert_rc 0 "'$1'"
  assert_has "OK" "'$1'"
}

msg_fail() { # message
  new_repo
  check "$1" main
  assert_rc 1 "'$1'"
  assert_has "FAIL header" "'$1'"
}

branch_ok() { # branch
  new_repo
  check "feat: x" "$1"
  assert_rc 0 "$1"
  assert_has "OK" "$1"
}

branch_fail() { # branch
  new_repo
  check "feat: x" "$1"
  assert_rc 1 "$1"
  assert_has "FAIL branch" "$1"
}

case_scope() { msg_ok "feat(config): add x"; }
case_no_scope() { msg_ok "feat: x"; }
case_bang() { msg_ok "feat!: x"; }
case_scope_bang() { msg_ok "fix(api)!: x"; }
case_upper_type() { msg_fail "Feat: x"; }
case_bad_type() { msg_fail "feature: x"; }
case_missing_colon() { msg_fail "fix(x) x"; }

case_body_ok() {
  new_repo
  check "$(printf 'fix(x): y\n\nbecause z')" main
  assert_rc 0 "header+blank+body"
}

case_body_no_blank() {
  new_repo
  check "$(printf 'fix(x): y\nbecause z')" main
  assert_rc 1 "header+body without blank line"
  assert_has "FAIL body" "header+body without blank line"
}

case_branch_key() { branch_ok "feature/PROJ-456-add-retention-policy-endpoint"; }
case_branch_num() { branch_ok "bugfix/789-fix-null-pointer-in-config-load"; }
case_branch_plain() { branch_ok "feature/update-ci-dependency"; }
case_branch_underscore() { branch_fail "feature/Add_Thing"; }
case_branch_short() { branch_fail "feature/x"; }
case_branch_two_words() { branch_fail "feature/PROJ-1-two-words"; }
case_branch_seven_words() { branch_fail "feature/a-b-c-d-e-f-g"; }

case_branch_base() {
  local b
  for b in main master dev; do
    new_repo
    check "feat: x" "$b"
    assert_rc 0 "$b"
    assert_has "SKIP base branch" "$b"
  done
}

case_branch_hotfix() {
  new_repo
  check "feat: x" "hotfix/1.2"
  assert_rc 1 "hotfix"
  assert_has "FAIL branch" "hotfix"
  assert_has "backport/hotfix: use the release skill's convention" "hotfix hint"
}

case_branch_default() {
  new_repo
  git checkout -q -b feature/add-default-branch-check
  check "feat: x"
  assert_rc 0 "branch from git"
  assert_has "OK" "branch from git"
}

case_no_branch() {
  new_repo
  git -c user.email=t@example.com -c user.name=test commit -q --allow-empty -m c
  git checkout -q --detach
  check "feat: x"
  assert_rc 0 "detached HEAD"
  assert_has "SKIP no current branch" "detached HEAD"
}

case_multiple_failures() {
  new_repo
  check "bad" "feature/x"
  assert_rc 1 "multiple"
  assert_has "FAIL header" "multiple"
  assert_has "FAIL branch" "multiple"
}

case_commitlint_note() {
  new_repo
  : >commitlint.config.js
  check "bad message" "feature/x"
  assert_rc 0 "commitlint"
  assert_has "NOTE project convention commitlint.config.js wins" "commitlint"
}

case_gitmessage_note() {
  new_repo
  : >.gitmessage
  check "bad message" main
  assert_rc 0 ".gitmessage"
  assert_has "NOTE project convention .gitmessage wins" ".gitmessage"
}

case_contributing_note() {
  new_repo
  : >CONTRIBUTING.md
  check "bad message" main
  assert_rc 1 "CONTRIBUTING does not override"
  assert_has "NOTE CONTRIBUTING.md may define commit rules" "CONTRIBUTING"
  assert_has "FAIL header" "CONTRIBUTING still validates"
  check "feat: x" main
  assert_rc 0 "CONTRIBUTING valid message"
  assert_has "NOTE CONTRIBUTING.md" "CONTRIBUTING valid message"
  assert_has "OK" "CONTRIBUTING valid message"
}

case_git_generated_headers() {
  local m
  new_repo
  for m in "Merge branch 'x' into main" 'Revert "feat: x"' "fixup! feat: x" "squash! fix: y" "amend! fix: y"; do
    check "$m" main
    assert_rc 0 "$m"
    assert_has "SKIP git-generated header" "$m"
  done
  check "Merged things" main
  assert_rc 1 "'Merged things' is not a Merge header"
}

case_strict() {
  new_repo
  : >commitlint.config.js
  check --strict "bad message" "feature/x"
  assert_rc 1 "--strict"
  assert_has "FAIL header" "--strict"
  check "feat: x" main --strict
  assert_rc 0 "--strict after args"
  assert_has "OK" "--strict valid"
}

case_file() {
  new_repo
  printf 'fix(x): y\n\nbody\n' >msg.txt
  check -F msg.txt main
  assert_rc 0 "-F valid"
  printf 'nonsense\n' >msg.txt
  check -F msg.txt main
  assert_rc 1 "-F invalid"
  assert_has "FAIL header" "-F invalid"
  check -F missing.txt main
  assert_rc 2 "-F missing file"
}

case_help_and_usage() {
  new_repo
  check --help
  assert_rc 0 "--help"
  [[ "$OUT" == *"--strict"* && "$OUT" == *"-F"* ]] || fail "--help must document -F and --strict: $OUT"
  check
  assert_rc 2 "no args"
}

run_case "feat with scope" case_scope
run_case "feat without scope" case_no_scope
run_case "breaking bang" case_bang
run_case "scope and bang" case_scope_bang
run_case "uppercase type fails" case_upper_type
run_case "unknown type fails" case_bad_type
run_case "missing colon fails" case_missing_colon
run_case "body with blank line" case_body_ok
run_case "body without blank line fails" case_body_no_blank
run_case "branch with key" case_branch_key
run_case "branch with number" case_branch_num
run_case "branch without id" case_branch_plain
run_case "branch with underscore/uppercase fails" case_branch_underscore
run_case "branch with 1 word fails" case_branch_short
run_case "branch with 2 words fails" case_branch_two_words
run_case "branch with 7 words fails" case_branch_seven_words
run_case "base branches skip" case_branch_base
run_case "hotfix branch fails with hint" case_branch_hotfix
run_case "branch defaults to git" case_branch_default
run_case "no current branch" case_no_branch
run_case "git-generated headers are exempt" case_git_generated_headers
run_case "header and branch both reported" case_multiple_failures
run_case "commitlint config wins" case_commitlint_note
run_case ".gitmessage wins" case_gitmessage_note
run_case "CONTRIBUTING only notes, still validates" case_contributing_note
run_case "--strict overrides project convention" case_strict
run_case "-F file" case_file
run_case "--help and usage" case_help_and_usage

cd / || exit 1
[[ $fails -eq 0 ]] || exit 1
