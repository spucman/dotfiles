#!/usr/bin/env bash
# Table test for ai/lib/portable.sh, ai/lib/install-common.sh and both installers.
# Usage: test-installers.sh   (run it under `bash` and `/bin/bash`)
# Every case runs in a fresh sandbox (own HOME and a synthetic repo fixture); the real ~ is never touched.
# Prints "PASS|FAIL <case>" plus one line per failed assertion; exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../lib.sh"
REAL_REPO=$REPO_ROOT

# shellcheck source=../../../lib/portable.sh
source "$AI_DIR/lib/portable.sh"

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/installers-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

passes=0
fails=0
case_fails=0
case_no=0
SB="" FIX="" H="" OUT="" RC=0

# ---- assertions ----

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

assert_eq() { # actual expected label
  [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"
}

assert_rc() { # expected label
  [[ "$RC" == "$1" ]] || fail "$2: expected exit $1, got $RC; output: $OUT"
}

assert_has() { # needle label
  [[ "$OUT" == *"$1"* ]] || fail "$2: output lacks '$1'; output: $OUT"
}

assert_lacks() { # needle label
  [[ "$OUT" != *"$1"* ]] || fail "$2: output has '$1'; output: $OUT"
}

assert_link() { # path target
  if [[ ! -L "$1" ]]; then
    fail "$1 is not a symlink"
  elif [[ "$(resolve_path "$1")" != "$(resolve_path "$2")" ]]; then
    fail "$1 points to $(readlink "$1"), expected $2"
  fi
}

assert_no_path() { # path
  if [[ -e "$1" || -L "$1" ]]; then
    fail "$1 should not exist"
  fi
}

# ---- sandbox ----

make_exec() { # path [content]
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "${2:-#!/usr/bin/env bash}" >"$1"
  chmod +x "$1"
}

make_file() { # path [content]
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "${2:-x}" >"$1"
}

make_agent() { # path: minimal agent in the constrained source format the generator parses
  make_file "$1" '---
description: >
  Test agent.
mode: subagent
model: claude-agent/sonnet#medium
permissions:
  - { action: subagent, resource: "*", effect: deny }
---
Body.'
}

make_fixture() {
  mkdir -p "$FIX/ai/lib"
  cp "$AI_DIR"/install-*.sh "$FIX/ai/" 2>/dev/null
  cp "$AI_DIR"/lib/*.sh "$AI_DIR"/lib/*.py "$FIX/ai/lib/" 2>/dev/null
  make_file "$FIX/ai/skills/alpha/SKILL.md"
  make_agent "$FIX/ai/agents/a.md"
  make_file "$FIX/ai/rules/r.md"
  make_file "$FIX/config/opencode/opencode.jsonc" '{}'
  make_file "$FIX/config/opencode/cli.json" '{}'
  make_file "$FIX/config/claude/settings.json" '{"a":1}'
  make_file "$FIX/config/claude/CLAUDE.md"
  make_exec "$FIX/config/claude/statusline-command.sh"
  make_file "$FIX/config/claude/themes/t.json" '{}'
  make_exec "$FIX/config/claude/hooks/h.sh"
  make_exec "$FIX/config/claude/hooks/agent-write-guard.sh"
  make_exec "$FIX/scripts/jdt-ls"
  make_exec "$FIX/scripts/typescript-ls"
  make_exec "$FIX/scripts/claude-usage"
  make_exec "$FIX/scripts/zoom_update.sh"
  make_exec "$FIX/scripts/tests/test-x.sh"
}

new_sandbox() {
  case_no=$((case_no + 1))
  SB="$TMP_ROOT/case$case_no"
  FIX="$SB/repo"
  H="$SB/home"
  mkdir -p "$FIX" "$H"
  make_fixture
}

# run <script-name> [args]: runs an installer from the fixture repo with the sandbox HOME under the current bash.
run() {
  local script="$1"
  shift
  OUT="$(HOME="$H" "$BASH" "$FIX/ai/$script" "$@" 2>&1)"
  RC=$?
}

run_oc() { run install-opencode.sh "$@"; }
run_oc_real() {
  OUT="$(HOME="$H" "$BASH" "$REAL_REPO/ai/install-opencode.sh" 2>&1)"
  RC=$?
}
run_cc_real() {
  OUT="$(HOME="$H" "$BASH" "$REAL_REPO/ai/install-claude-code.sh" 2>&1)"
  RC=$?
}
run_cc() { run install-claude-code.sh "$@"; }

# ---- cases ----

case_resolve_path() {
  local d="$SB/rp" out
  mkdir -p "$d/real/sub"
  : >"$d/real/file"
  ln -s real "$d/dirlink"
  ln -s real/file "$d/filelink"
  ln -s filelink "$d/chain"
  ln -s ../real/sub "$d/real/sub/up"

  assert_eq "$(resolve_path "$d/filelink")" "$d/real/file" "file symlink"
  assert_eq "$(resolve_path "$d/chain")" "$d/real/file" "symlink chain"
  assert_eq "$(resolve_path "$d/dirlink")" "$d/real" "dir symlink"
  assert_eq "$(resolve_path "$d/dirlink/file")" "$d/real/file" "file below dir symlink"
  assert_eq "$(resolve_path "$d/real/sub/../file")" "$d/real/file" "dot-dot"
  assert_eq "$(resolve_path "$d/real/new")" "$d/real/new" "missing last component"
  out="$(resolve_path "$d/nodir/x" 2>&1)"
  assert_eq "$?" "1" "missing parent exit"
  [[ "$out" == *"no such directory"* ]] || fail "missing parent message: $out"
  ln -s loop2 "$d/loop1"
  ln -s loop1 "$d/loop2"
  resolve_path "$d/loop1" >/dev/null 2>&1
  assert_eq "$?" "1" "symlink loop exit"
}

case_sha256() {
  local f="$SB/abc" want="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

  printf 'abc' >"$f"
  assert_eq "$(sha256 "$f")" "$want" "file"
  assert_eq "$(printf 'abc' | sha256)" "$want" "stdin"
  sha256 "$SB/missing" >/dev/null 2>&1
  [[ $? -ne 0 ]] || fail "missing file should fail"
}

case_os_arch() {
  local out
  out="$(os_arch)"
  [[ "$out" =~ ^(darwin-arm64|darwin-x86_64|linux-x86_64|linux-aarch64)$ ]] || fail "host os_arch: '$out'"

  out="$(uname() { if [[ "$1" == "-s" ]]; then echo Plan9; else echo mips; fi; }; os_arch 2>&1)"
  assert_eq "$?" "1" "unsupported exit"
  [[ "$out" == *"unsupported platform: Plan9 mips"* ]] || fail "unsupported message: $out"
  out="$(uname() { if [[ "$1" == "-s" ]]; then echo Linux; else echo aarch64; fi; }; os_arch)"
  assert_eq "$out" "linux-aarch64" "stubbed linux aarch64"
}

case_oc_fresh() {
  run_oc
  assert_rc 0 "fresh opencode"
  local cfg="$H/.config/opencode"
  assert_link "$cfg/skills/alpha" "$FIX/ai/skills/alpha"
  assert_link "$cfg/agents/a.md" "$FIX/ai/agents/a.md"
  assert_link "$cfg/rules/r.md" "$FIX/ai/rules/r.md"
  assert_link "$cfg/opencode.jsonc" "$FIX/config/opencode/opencode.jsonc"
  assert_link "$cfg/cli.json" "$FIX/config/opencode/cli.json"
  assert_link "$H/.local/bin/jdtls" "$FIX/scripts/jdt-ls"
}

case_cc_fresh() {
  run_cc
  assert_rc 0 "fresh claude"
  assert_link "$H/.claude/settings.json" "$FIX/config/claude/settings.json"
  assert_link "$H/.claude/CLAUDE.md" "$FIX/config/claude/CLAUDE.md"
  assert_link "$H/.claude/statusline-command.sh" "$FIX/config/claude/statusline-command.sh"
  assert_link "$H/.claude/themes/t.json" "$FIX/config/claude/themes/t.json"
  assert_link "$H/.claude/hooks/h.sh" "$FIX/config/claude/hooks/h.sh"
  assert_link "$H/.claude/skills/alpha" "$FIX/ai/skills/alpha"
  assert_link "$H/.local/bin/typescript-language-server" "$FIX/scripts/typescript-ls"
}

case_oc_idempotent() {
  run_oc
  run_oc
  assert_rc 0 "second opencode run"
  assert_has "no changes" "second opencode run"
  assert_lacks "linked:" "second opencode run"
  assert_lacks "pruned:" "second opencode run"
}

case_cc_idempotent() {
  run_cc
  run_cc
  assert_rc 0 "second claude run"
  assert_has "no changes" "second claude run"
  assert_lacks "linked:" "second claude run"
}

case_both_share_home() {
  run_oc
  run_cc
  assert_rc 0 "claude after opencode"
  assert_lacks "CONFLICT" "claude after opencode"
  run_oc
  assert_rc 0 "opencode after claude"
  assert_has "no changes" "opencode after claude"
}

case_prune_stale() {
  local foreign="$H/.config/opencode/skills/foreign-dangling"
  run_oc
  run_cc
  ln -s /nonexistent/elsewhere "$foreign"
  rm -rf "$FIX/ai/skills/alpha"
  rm "$FIX/config/claude/themes/t.json"
  rm "$FIX/scripts/claude-usage"

  run_oc
  assert_rc 0 "opencode prune"
  assert_has "pruned: $H/.config/opencode/skills/alpha" "opencode prune"
  assert_no_path "$H/.config/opencode/skills/alpha"
  [[ -L "$foreign" ]] || fail "dangling link outside the repo must be kept"

  run_cc
  assert_rc 0 "claude prune"
  assert_has "pruned: $H/.claude/themes/t.json" "claude prune"
  assert_no_path "$H/.claude/themes/t.json"
  assert_no_path "$H/.claude/skills/alpha"
  assert_no_path "$H/.local/bin/claude-usage"
}

case_conflict_real_file() {
  mkdir -p "$H/.config/opencode/skills/alpha"
  run_oc
  assert_rc 1 "real file/dir conflicts"
  assert_has "1 conflict(s)" "conflict count"
  assert_has "  $H/.config/opencode/skills/alpha" "conflict list: skill dir"
  assert_link "$H/.config/opencode/cli.json" "$FIX/config/opencode/cli.json"
}

case_conflict_foreign_symlink() {
  mkdir -p "$H/.local/bin"
  ln -s /etc/hosts "$H/.local/bin/jdtls"
  run_cc
  assert_rc 1 "foreign symlink conflicts"
  assert_has "1 conflict(s)" "conflict count"
  assert_has "  $H/.local/bin/jdtls" "conflict list: jdtls"
  assert_link "$H/.claude/CLAUDE.md" "$FIX/config/claude/CLAUDE.md"
}

case_review_rules_link_untouched() {
  mkdir -p "$H/.config/ai"
  ln -s /etc/hosts "$H/.config/ai/review-rules.md"
  run_oc
  assert_rc 0 "opencode with user-managed review-rules link"
  run_cc
  assert_rc 0 "claude with user-managed review-rules link"
  assert_eq "$(readlink "$H/.config/ai/review-rules.md")" "/etc/hosts" "review-rules link left unchanged"
}

case_hook_name_conflict() {
  make_exec "$FIX/ai/hooks/h.sh"
  run_cc
  assert_rc 1 "hook in both dirs"
  assert_has "provided by both ai/hooks and config/claude/hooks" "hook conflict"
  assert_no_path "$H/.claude/hooks/h.sh"
}

case_missing_source() {
  rm "$FIX/config/opencode/cli.json"
  run_oc
  assert_rc 1 "opencode missing source"
  assert_has "source missing: $FIX/config/opencode/cli.json" "opencode missing source"

  rm "$FIX/config/claude/CLAUDE.md"
  run_cc
  assert_rc 1 "claude missing source"
  assert_has "source missing: $FIX/config/claude/CLAUDE.md" "claude missing source"
}

case_settings_stop() {
  mkdir -p "$H/.claude"
  echo '{"mine":true}' >"$H/.claude/settings.json"
  run_cc
  assert_rc 1 "settings stop"
  assert_has "STOP: ~/.claude/settings.json exists" "settings stop"
  assert_has "--replace-settings" "settings stop hint"
  assert_eq "$(cat "$H/.claude/settings.json")" '{"mine":true}' "real settings untouched"
  assert_no_path "$H/.claude/CLAUDE.md"
}

case_settings_replace() {
  local bak
  mkdir -p "$H/.claude"
  echo '{"mine":true}' >"$H/.claude/settings.json"
  run_cc --replace-settings
  assert_rc 0 "replace-settings"
  assert_link "$H/.claude/settings.json" "$FIX/config/claude/settings.json"
  bak="$(ls "$H/.claude"/settings.json.bak-* 2>/dev/null | head -n 1)"
  [[ -n "$bak" ]] || fail "no backup written"
  assert_eq "$(cat "${bak:-/nonexistent}" 2>/dev/null)" '{"mine":true}' "backup content"
  assert_has "backed up:" "replace-settings"
}

case_settings_same_file_guard() {
  ln -s "$FIX/config/claude" "$H/.claude"
  run_cc
  assert_rc 0 "claude dir linked into repo"
  assert_lacks "CONFLICT" "linked claude dir"
  [[ -f "$FIX/config/claude/settings.json" && ! -L "$FIX/config/claude/settings.json" ]] ||
    fail "repo settings.json was replaced"
  assert_eq "$(cat "$FIX/config/claude/settings.json")" '{"a":1}' "repo settings content"
  [[ -f "$FIX/config/claude/CLAUDE.md" && ! -L "$FIX/config/claude/CLAUDE.md" ]] || fail "repo CLAUDE.md replaced"
}

case_bin_names() {
  run_oc
  assert_link "$H/.local/bin/jdtls" "$FIX/scripts/jdt-ls"
  assert_link "$H/.local/bin/typescript-language-server" "$FIX/scripts/typescript-ls"
  assert_link "$H/.local/bin/claude-usage" "$FIX/scripts/claude-usage"
  assert_link "$H/.local/bin/zoom-update" "$FIX/scripts/zoom_update.sh"
  assert_no_path "$H/.local/bin/tests"
  assert_no_path "$H/.local/bin/jdt-ls"
  assert_no_path "$H/.local/bin/zoom_update.sh"
}

case_bin_ai_bin() {
  mkdir -p "$FIX/ai/bin"
  run_oc
  assert_rc 0 "empty ai/bin"
  make_exec "$FIX/ai/bin/tool"
  mkdir -p "$FIX/ai/bin/subdir"
  run_cc
  assert_rc 0 "ai/bin with tool"
  assert_link "$H/.local/bin/tool" "$FIX/ai/bin/tool"
  assert_no_path "$H/.local/bin/subdir"
}

case_bin_dirs_missing() {
  rm -rf "$FIX/scripts"
  run_oc
  assert_rc 0 "no scripts dir and no ai/bin"
  assert_no_path "$H/.local/bin"
}

case_check_mode() {
  local before
  run_oc --check
  assert_rc 0 "opencode --check"
  assert_has "would link:" "opencode --check"
  assert_has "(--check, nothing written)" "opencode --check"
  run_cc --check
  assert_rc 0 "claude --check"
  assert_has "would link:" "claude --check"
  before="$(find "$H" | wc -l | tr -d ' ')"
  assert_eq "$before" "1" "--check wrote into HOME"

  run_oc
  run_cc
  run_oc --check
  assert_has "no changes" "--check after install"
  rm -rf "$FIX/ai/skills/alpha"
  run_oc --check
  assert_has "would prune:" "--check prune"
  [[ -L "$H/.config/opencode/skills/alpha" ]] || fail "--check must not prune"
}

case_nonexec_hook_warns() {
  chmod -x "$FIX/config/claude/hooks/h.sh"
  run_cc
  assert_rc 0 "non-executable hook"
  assert_has "not executable" "non-executable hook"
}

case_bad_args() {
  run_oc --bogus
  assert_rc 2 "opencode bad arg"
  run_cc --bogus
  assert_rc 2 "claude bad arg"
  run_cc --check --replace-settings --extra
  assert_rc 2 "claude too many args"
}

agent_marker_ok() { # file: second line carries the GENERATED marker
  [[ "$(sed -n 2p "$1" 2>/dev/null)" == "# GENERATED by ai/lib/gen-claude-agents.sh"* ]] ||
    fail "$1 lacks the GENERATED marker"
}

case_cc_agents_fresh() {
  run_cc
  assert_rc 0 "fresh claude agents"
  agent_marker_ok "$H/.claude/agents/a.md"
  [[ ! -L "$H/.claude/agents/a.md" ]] || fail "generated agent must be a file, not a link"
  OUT="$("$BASH" "$FIX/ai/lib/gen-claude-agents.sh" --check "$FIX/ai/agents" "$H/.claude/agents" 2>&1)"
  RC=$?
  assert_rc 0 "generator --check after install"
}

case_cc_agents_idempotent() {
  run_cc
  run_cc
  assert_rc 0 "second claude agents run"
  assert_has "no changes" "second claude agents run"
  assert_lacks "wrote:" "second claude agents run"
}

case_cc_agents_updated() {
  run_cc
  make_file "$FIX/ai/agents/a.md" "$(sed 's/^Body\./Body changed./' "$FIX/ai/agents/a.md")"
  run_cc
  assert_rc 0 "source agent edited"
  assert_has "wrote: a.md" "source agent edited"
  grep -q 'Body changed' "$H/.claude/agents/a.md" || fail "edited body not regenerated"
}

case_cc_agents_prune() {
  make_agent "$FIX/ai/agents/b.md"
  run_cc
  assert_rc 0 "two agents"
  agent_marker_ok "$H/.claude/agents/b.md"
  rm "$FIX/ai/agents/b.md"
  run_cc
  assert_rc 0 "agent source removed"
  assert_has "pruned: b.md" "agent source removed"
  assert_no_path "$H/.claude/agents/b.md"
  agent_marker_ok "$H/.claude/agents/a.md"
}

case_cc_agents_conflict() {
  mkdir -p "$H/.claude/agents"
  echo mine >"$H/.claude/agents/a.md"
  run_cc
  assert_rc 1 "marker-less agent file"
  assert_has "CONFLICT" "marker-less agent file"
  assert_has "1 conflict(s)" "marker-less agent file"
  assert_has "  $H/.claude/agents/a.md" "conflict list: agent"
  assert_eq "$(cat "$H/.claude/agents/a.md")" "mine" "marker-less agent untouched"
  assert_link "$H/.claude/CLAUDE.md" "$FIX/config/claude/CLAUDE.md"
  assert_link "$H/.claude/skills/alpha" "$FIX/ai/skills/alpha"
  assert_link "$H/.local/bin/jdtls" "$FIX/scripts/jdt-ls"
}

case_cc_agents_conflict_check() {
  mkdir -p "$H/.claude/agents"
  echo mine >"$H/.claude/agents/a.md"
  run_cc --check
  assert_rc 1 "--check with marker-less agent file"
  assert_has "  $H/.claude/agents/a.md" "--check conflict list"
  assert_eq "$(cat "$H/.claude/agents/a.md")" "mine" "--check keeps marker-less agent"
}

case_cc_agents_check() {
  run_cc --check
  assert_rc 0 "--check fresh"
  assert_has "would" "--check fresh"
  assert_no_path "$H/.claude"
  run_cc
  make_file "$FIX/ai/agents/a.md" "$(sed 's/^Body\./Body changed./' "$FIX/ai/agents/a.md")"
  run_cc --check
  assert_rc 0 "--check with a changed source"
  assert_has "change(s) would be made" "--check with a changed source"
  grep -q 'Body changed' "$H/.claude/agents/a.md" && fail "--check rewrote the agent"
  rm "$FIX/ai/agents/a.md"
  make_agent "$FIX/ai/agents/c.md"
  run_cc --check
  assert_no_path "$H/.claude/agents/c.md"
  [[ -f "$H/.claude/agents/a.md" ]] || fail "--check pruned the agent"
}

case_cc_agents_bad_source() {
  make_file "$FIX/ai/agents/bad.md" "no frontmatter here"
  run_cc
  assert_rc 1 "unparseable agent source"
  assert_has "conflict(s)" "unparseable agent source"
  assert_link "$H/.claude/CLAUDE.md" "$FIX/config/claude/CLAUDE.md"
}

make_guarded_agent() { # path: agent whose edit scope needs the guard hook
  make_file "$1" '---
description: >
  Guarded test agent.
mode: subagent
model: claude-agent/sonnet#medium
permissions:
  - { action: edit, resource: "*", effect: deny }
  - { action: edit, resource: "*.tmp/reports/*", effect: allow }
---
Body.'
}

case_cc_guarded_agent_ok() {
  make_guarded_agent "$FIX/ai/agents/g.md"
  run_cc
  assert_rc 0 "guarded agent with the hook linked first"
  grep -q 'onFailure: block' "$H/.claude/agents/g.md" || fail "generated hook lacks onFailure: block"
}

case_cc_guarded_agent_nonexec_guard() {
  make_guarded_agent "$FIX/ai/agents/g.md"
  chmod -x "$FIX/config/claude/hooks/agent-write-guard.sh"
  run_cc
  assert_rc 1 "guarded agent, non-executable guard"
  assert_has "g.md needs" "guarded agent, non-executable guard"
  assert_no_path "$H/.claude/agents/g.md"
  [[ -f "$H/.claude/agents/a.md" ]] || fail "unguarded agent should still be generated"
}

case_cc_agents_symlink_migration() {
  mkdir -p "$H/.claude/agents"
  ln -s "$FIX/ai/agents/a.md" "$H/.claude/agents/a.md"
  run_cc
  assert_rc 1 "previously symlinked agent"
  assert_has "HINT: $H/.claude/agents/a.md is a symlink" "previously symlinked agent"
  assert_has "rm '$H/.claude/agents/a.md'" "previously symlinked agent"
  [[ -L "$H/.claude/agents/a.md" ]] || fail "old symlink must stay untouched"
}

case_guard_hook_linked() {
  run_cc
  assert_rc 0 "guard hook"
  assert_link "$H/.claude/hooks/agent-write-guard.sh" "$FIX/config/claude/hooks/agent-write-guard.sh"
  [[ -x "$H/.claude/hooks/agent-write-guard.sh" ]] || fail "linked guard hook is not executable"
}

case_real_repo() {
  OUT="$(HOME="$H" "$BASH" "$REAL_REPO/ai/install-opencode.sh" 2>&1)"
  RC=$?
  assert_rc 0 "real repo opencode"
  OUT="$(HOME="$H" "$BASH" "$REAL_REPO/ai/install-claude-code.sh" 2>&1)"
  RC=$?
  assert_rc 0 "real repo claude"
  assert_link "$H/.config/opencode/skills/ast-grep" "$REAL_REPO/ai/skills/ast-grep"
  assert_link "$H/.claude/skills/ast-grep" "$REAL_REPO/ai/skills/ast-grep"
  assert_link "$H/.local/bin/jdtls" "$REAL_REPO/scripts/jdt-ls"
  assert_link "$H/.local/bin/typescript-language-server" "$REAL_REPO/scripts/typescript-ls"
  assert_link "$H/.local/bin/claude-usage" "$REAL_REPO/scripts/claude-usage"
  assert_link "$H/.local/bin/zoom-update" "$REAL_REPO/scripts/zoom_update.sh"
  assert_link "$H/.claude/hooks/agent-write-guard.sh" "$REAL_REPO/config/claude/hooks/agent-write-guard.sh"
  [[ -x "$H/.claude/hooks/agent-write-guard.sh" ]] || fail "real guard hook is not executable"
}

case_real_repo_all_skills_and_agents() {
  local dir name src_agent n_src=0 n_dst=0
  run_oc_real
  run_cc_real
  assert_rc 0 "real repo claude"
  for dir in "$REAL_REPO"/ai/skills/*/; do
    [[ -f "${dir}SKILL.md" ]] || continue
    name="$(basename "$dir")"
    assert_link "$H/.claude/skills/$name" "${dir%/}"
    assert_link "$H/.config/opencode/skills/$name" "${dir%/}"
  done
  for name in orchestration task-schema impl-protocol init-deep ast-grep; do
    [[ -f "$REAL_REPO/ai/skills/$name/SKILL.md" ]] || fail "pipeline skill $name missing in the repo"
  done
  for src_agent in "$REAL_REPO"/ai/agents/*.md; do
    n_src=$((n_src + 1))
    agent_marker_ok "$H/.claude/agents/${src_agent##*/}"
  done
  for src_agent in "$H"/.claude/agents/*.md; do
    n_dst=$((n_dst + 1))
  done
  assert_eq "$n_dst" "$n_src" "generated agent count"
  OUT="$("$BASH" "$REAL_REPO/ai/lib/gen-claude-agents.sh" --check "$REAL_REPO/ai/agents" "$H/.claude/agents" 2>&1)"
  RC=$?
  assert_rc 0 "real generator --check"
  run_cc_real
  assert_has "no changes" "second real claude run"
}

CASES=(
  case_resolve_path case_sha256 case_os_arch
  case_oc_fresh case_cc_fresh case_oc_idempotent case_cc_idempotent case_both_share_home
  case_prune_stale case_conflict_real_file case_conflict_foreign_symlink case_review_rules_link_untouched case_hook_name_conflict
  case_missing_source case_settings_stop case_settings_replace case_settings_same_file_guard
  case_bin_names case_bin_ai_bin case_bin_dirs_missing case_check_mode case_nonexec_hook_warns
  case_cc_agents_fresh case_cc_agents_idempotent case_cc_agents_updated case_cc_agents_prune
  case_cc_agents_conflict case_cc_agents_conflict_check case_cc_agents_check case_cc_agents_bad_source
  case_guard_hook_linked case_cc_guarded_agent_ok case_cc_guarded_agent_nonexec_guard
  case_cc_agents_symlink_migration
  case_bad_args case_real_repo case_real_repo_all_skills_and_agents
)

for name in "${CASES[@]}"; do
  case_fails=0
  new_sandbox
  "$name"
  if [[ $case_fails -eq 0 ]]; then
    echo "PASS $name"
    passes=$((passes + 1))
  else
    echo "FAIL $name"
    fails=$((fails + 1))
  fi
done

echo "$passes passed, $fails failed"
[[ $fails -eq 0 ]]
