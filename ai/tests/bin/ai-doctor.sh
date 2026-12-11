#!/usr/bin/env bash
# Sandbox test for ai/bin/ai-doctor: the real installers run into a mktemp HOME, then single mutations.
# Usage: ai-doctor.sh   (run it under `bash` and `/bin/bash`)
# The real ~ is never touched. Prints "PASS|FAIL <case>" plus one line per failed assertion; exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
DOCTOR="$AI_DIR/bin/ai-doctor"

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/ai-doctor-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

fails=0
case_fails=0
case_no=0
SB="" OUT="" RC=0

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

assert_rc() { # expected label
  [[ "$RC" == "$1" ]] || fail "$2: expected exit $1, got $RC; output: $OUT"
}

assert_line() { # extended-regex label   (matches one whole output line)
  printf '%s\n' "$OUT" | grep -Eq "$1" || fail "$2: no line matches '$1'; output: $OUT"
}

assert_no_line() { # extended-regex label
  if printf '%s\n' "$OUT" | grep -Eq "$1"; then
    fail "$2: unexpected line matching '$1'; output: $OUT"
  fi
}

# pristine HOME: both real installers run once; every case gets a cp -R copy (links stay links, pointing at the repo)
PRISTINE="$TMP_ROOT/pristine"
mkdir -p "$PRISTINE"
HOME="$PRISTINE" bash "$AI_DIR/install-opencode.sh" >/dev/null 2>&1 || { echo "FAIL installer opencode"; exit 1; }
HOME="$PRISTINE" bash "$AI_DIR/install-claude-code.sh" >/dev/null 2>&1 || { echo "FAIL installer claude-code"; exit 1; }
# global review rules are user-managed (installers do not link them): fixture link to a file outside the repo
mkdir -p "$PRISTINE/.config/ai"
echo rules >"$TMP_ROOT/review-rules.md"
ln -s "$TMP_ROOT/review-rules.md" "$PRISTINE/.config/ai/review-rules.md"
[[ "$(readlink "$PRISTINE/.claude/settings.json")" == "$REPO_ROOT/"* ]] || {
  echo "FAIL pristine sandbox links do not point at the repo"
  exit 1
}

# new_sandbox: fresh HOME copied from the pristine one (cp -R keeps symlinks as symlinks)
new_sandbox() {
  case_no=$((case_no + 1))
  SB="$TMP_ROOT/case$case_no"
  cp -R "$PRISTINE" "$SB" || fail "copying the pristine sandbox failed"
}

# doctor [args...]: runs the doctor in the sandbox; PATH puts the sandbox ~/.local/bin first unless DOCTOR_PATH is set
doctor() {
  OUT=$(HOME="$SB" PATH="${DOCTOR_PATH:-$SB/.local/bin:$PATH}" bash "$DOCTOR" "$@" 2>&1)
  RC=$?
}

run_case() { # name function
  case_fails=0
  new_sandbox
  "$2"
  if [[ $case_fails -eq 0 ]]; then
    echo "PASS $1"
  else
    echo "FAIL $1"
    fails=$((fails + 1))
  fi
}

first_skill() { # prints the name of one repo skill
  basename "$(find "$AI_DIR/skills" -mindepth 1 -maxdepth 1 -type d | sort | head -n1)"
}

case_healthy() {
  doctor
  assert_rc 0 "healthy sandbox"
  assert_no_line '^FAIL ' "healthy sandbox"
  assert_line '^OK skills-claude ' "healthy sandbox"
  assert_line '^OK skills-opencode ' "healthy sandbox"
  assert_line '^OK agents-sync ' "generated agents match the sources"
  assert_line '^OK agent-write-guard ' "guard hook installed"
  assert_line '^OK helper-ai-doctor ' "ai-doctor helper on PATH"
  assert_line '^OK helper-ai-stack ' "ai-stack helper on PATH"
  assert_line '^OK helper-ai-changes ' "ai-changes helper on PATH"
  assert_no_line '^SKIP agents' "agents check is live"
}

case_stale_agent_content() {
  echo "tampered" >>"$SB/.claude/agents/coder.md"
  doctor
  assert_rc 1 "edited generated agent"
  assert_line '^FAIL agents-sync .*DIFF coder\.md.*ai/install-claude-code\.sh' "edited generated agent"
}

case_stale_agent_source_hash() {
  sed 's/(sha256 [0-9a-f]*)/(sha256 0000)/' "$SB/.claude/agents/scout.md" >"$SB/scout.new"
  mv "$SB/scout.new" "$SB/.claude/agents/scout.md"
  doctor
  assert_rc 1 "agent generated from an older source"
  assert_line '^FAIL agents-sync .*STALE scout\.md' "agent generated from an older source"
}

case_missing_agent() {
  rm "$SB/.claude/agents/coder.md"
  doctor
  assert_rc 1 "missing generated agent"
  assert_line '^FAIL agents-sync .*MISSING coder\.md.*ai/install-claude-code\.sh' "missing generated agent"
}

case_extra_agent() {
  cp "$SB/.claude/agents/coder.md" "$SB/.claude/agents/removed-agent.md"
  doctor
  assert_rc 1 "generated agent without a source"
  assert_line '^FAIL agents-sync .*EXTRA removed-agent\.md' "generated agent without a source"
}

case_handwritten_agent_ignored() {
  printf -- '---\nname: mine\n---\nhand written\n' >"$SB/.claude/agents/mine.md"
  doctor
  assert_rc 0 "marker-less user agent"
  assert_line '^OK agents-sync ' "marker-less user agent"
}

case_agents_sync_claude_only() {
  doctor --harness opencode
  assert_no_line '^[A-Z]+ agents-sync ' "opencode-only run skips the claude agent check"
  assert_no_line '^[A-Z]+ agent-write-guard ' "opencode-only run skips the guard check"
}

case_missing_guard_hook() {
  rm "$SB/.claude/hooks/agent-write-guard.sh"
  doctor
  assert_rc 1 "missing guard hook"
  assert_line '^FAIL agent-write-guard .*missing' "missing guard hook"
}

case_non_executable_guard_hook() {
  rm "$SB/.claude/hooks/agent-write-guard.sh"
  cp "$REPO_ROOT/config/claude/hooks/agent-write-guard.sh" "$SB/.claude/hooks/agent-write-guard.sh"
  chmod -x "$SB/.claude/hooks/agent-write-guard.sh"
  doctor
  assert_rc 1 "non-executable guard hook"
  assert_line '^FAIL agent-write-guard .*not executable' "non-executable guard hook"
}

case_missing_guard_hook_unreferenced() {
  grep -l 'agent-write-guard\.sh' "$SB"/.claude/agents/*.md | xargs rm -f
  rm "$SB/.claude/hooks/agent-write-guard.sh"
  doctor
  assert_line '^WARN agent-write-guard .*missing' "missing guard hook, no agent uses it"
}

case_missing_helper() {
  rm "$SB/.local/bin/ai-stack"
  doctor
  assert_rc 0 "missing helper is only a warning"
  assert_line '^WARN helper-ai-stack .*ai-stack' "missing helper"
  assert_line '^OK helper-ai-changes ' "other helpers unaffected"
}

case_shadowed_helper() {
  mkdir -p "$TMP_ROOT/shadowh$case_no"
  printf '#!/bin/sh\nexit 0\n' >"$TMP_ROOT/shadowh$case_no/ai-changes"
  chmod +x "$TMP_ROOT/shadowh$case_no/ai-changes"
  DOCTOR_PATH="$TMP_ROOT/shadowh$case_no:$SB/.local/bin:$PATH" doctor
  assert_line '^WARN helper-ai-changes .*shadowed' "shadowed helper"
}

case_pipeline_skills_linked() {
  local name
  for name in orchestration task-schema impl-protocol init-deep; do
    [[ -d "$AI_DIR/skills/$name" ]] || fail "pipeline skill $name missing in the repo"
    [[ -L "$SB/.claude/skills/$name" ]] || fail "$name not linked for claude in the sandbox"
    [[ -L "$SB/.config/opencode/skills/$name" ]] || fail "$name not linked for opencode in the sandbox"
  done
  rm "$SB/.claude/skills/orchestration"
  doctor
  assert_line '^FAIL skills-claude .*orchestration' "pipeline skill missing for claude"
  rm "$SB/.config/opencode/skills/init-deep"
  doctor
  assert_line '^FAIL skills-opencode .*init-deep' "pipeline skill missing for opencode"
}

case_healthy_via_symlink() {
  OUT=$(HOME="$SB" PATH="$SB/.local/bin:$PATH" "$SB/.local/bin/ai-doctor" 2>&1)
  RC=$?
  assert_rc 0 "doctor run through its ~/.local/bin symlink"
  assert_no_line '^FAIL ' "doctor run through its symlink"
}

case_missing_skill_link() {
  rm "$SB/.claude/skills/$(first_skill)"
  doctor
  assert_rc 1 "missing claude skill link"
  assert_line '^FAIL skills-claude ' "missing claude skill link"
}

case_missing_skill_link_opencode() {
  rm "$SB/.config/opencode/skills/$(first_skill)"
  doctor
  assert_rc 1 "missing opencode skill link"
  assert_line '^FAIL skills-opencode ' "missing opencode skill link"
}

case_harness_scoped() {
  rm "$SB/.config/opencode/skills/$(first_skill)"
  doctor --harness claude
  assert_rc 0 "opencode breakage ignored for --harness claude"
  assert_no_line '^[A-Z]+ [a-z-]+-opencode ' "claude-only run lists no opencode check"
}

case_herdr_missing_is_warn() {
  mkdir -p "$SB/.claude/hooks"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$SB/.claude/hooks/herdr-agent-state.sh"
  chmod +x "$SB/.claude/hooks/herdr-agent-state.sh"
  doctor
  assert_rc 0 "herdr present"
  assert_line '^OK hook-targets ' "herdr present"
  rm "$SB/.claude/hooks/herdr-agent-state.sh"
  doctor
  assert_rc 0 "herdr removed is not a failure"
  assert_line '^WARN hook-targets .*herdr-agent-state' "herdr removed warns"
  assert_no_line '^FAIL ' "herdr removed"
}

case_path_without_local_bin() {
  DOCTOR_PATH="$PATH" doctor
  assert_rc 1 "PATH without ~/.local/bin"
  assert_line '^FAIL path-local-bin ' "PATH without ~/.local/bin"
}

case_shadowed_wrapper() {
  mkdir -p "$TMP_ROOT/shadow$case_no"
  printf '#!/bin/sh\nexit 0\n' >"$TMP_ROOT/shadow$case_no/jdtls"
  chmod +x "$TMP_ROOT/shadow$case_no/jdtls"
  DOCTOR_PATH="$TMP_ROOT/shadow$case_no:$SB/.local/bin:$PATH" doctor
  assert_rc 1 "jdtls shadowed"
  assert_line '^FAIL path-jdtls ' "jdtls shadowed"
  assert_line '^OK path-typescript-language-server ' "unshadowed wrapper stays OK"
}

case_dangling_link() {
  ln -s "$SB/nowhere" "$SB/.claude/skills/ghost"
  doctor
  assert_rc 1 "dangling claude link"
  assert_line '^FAIL dangling-claude .*ghost' "dangling claude link"
}

case_dangling_link_opencode() {
  ln -s "$SB/nowhere" "$SB/.config/opencode/agents/ghost.md"
  doctor
  assert_rc 1 "dangling opencode link"
  assert_line '^FAIL dangling-opencode .*ghost' "dangling opencode link"
}

case_non_executable_hook() {
  printf '#!/usr/bin/env bash\nexit 0\n' >"$SB/.claude/hooks/other.sh"
  doctor
  assert_rc 1 "non-executable hook"
  assert_line '^FAIL hooks-executable .*other.sh' "non-executable hook"
}

case_settings_not_json() {
  rm "$SB/.claude/settings.json"
  echo '{ broken' >"$SB/.claude/settings.json"
  doctor
  assert_rc 1 "settings.json not json"
  assert_line '^FAIL settings-json ' "settings.json not json"
}

case_failsoft_reverted() {
  rm "$SB/.claude/settings.json"
  jq '(.hooks.SessionStart[].hooks[].command) = "$HOME/.claude/hooks/herdr-agent-state.sh session"' \
    "$REPO_ROOT/config/claude/settings.json" >"$SB/.claude/settings.json"
  doctor
  assert_line '^WARN herdr-failsoft ' "reverted fail-soft command"
  assert_no_line '^FAIL settings-json ' "reverted fail-soft command"
}

case_failsoft_exit0_pattern() {
  rm "$SB/.claude/settings.json"
  jq '(.hooks.SessionStart[].hooks[].command) = "bash $HOME/.claude/hooks/herdr-agent-state.sh session || exit 0"' \
    "$REPO_ROOT/config/claude/settings.json" >"$SB/.claude/settings.json"
  doctor
  assert_line '^OK herdr-failsoft ' "|| exit 0 command is fail-soft"
}

case_missing_review_rules() {
  rm "$SB/.config/ai/review-rules.md"
  doctor
  assert_rc 0 "review-rules link absent is not a failure"
  assert_line '^WARN review-rules .*not found' "review-rules link absent"
}

case_unknown_argument() {
  doctor --bogus
  assert_rc 2 "unknown argument"
  doctor --harness nonsense
  assert_rc 2 "unknown harness"
}

run_case "healthy sandbox exits 0" case_healthy
run_case "healthy through ~/.local/bin symlink" case_healthy_via_symlink
run_case "missing claude skill link fails" case_missing_skill_link
run_case "missing opencode skill link fails" case_missing_skill_link_opencode
run_case "--harness limits the checks" case_harness_scoped
run_case "edited generated agent fails" case_stale_agent_content
run_case "agent from an older source fails" case_stale_agent_source_hash
run_case "missing generated agent fails" case_missing_agent
run_case "generated agent without source fails" case_extra_agent
run_case "hand-written agent is ignored" case_handwritten_agent_ignored
run_case "agent check is claude-only" case_agents_sync_claude_only
run_case "missing guard hook fails" case_missing_guard_hook
run_case "non-executable guard hook fails" case_non_executable_guard_hook
run_case "missing guard hook without users only warns" case_missing_guard_hook_unreferenced
run_case "missing helper warns" case_missing_helper
run_case "shadowed helper warns" case_shadowed_helper
run_case "pipeline skills linked in both harnesses" case_pipeline_skills_linked
run_case "missing herdr script warns, not fails" case_herdr_missing_is_warn
run_case "PATH without ~/.local/bin fails" case_path_without_local_bin
run_case "shadowed wrapper fails" case_shadowed_wrapper
run_case "dangling claude link fails" case_dangling_link
run_case "dangling opencode link fails" case_dangling_link_opencode
run_case "non-executable hook fails" case_non_executable_hook
run_case "settings.json not json fails" case_settings_not_json
run_case "reverted fail-soft herdr command warns" case_failsoft_reverted
run_case "herdr command with || exit 0 is fail-soft" case_failsoft_exit0_pattern
run_case "missing review-rules link warns" case_missing_review_rules
run_case "bad arguments exit 2" case_unknown_argument

[[ $fails -eq 0 ]]
