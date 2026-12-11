#!/usr/bin/env bash
# Table test for ai/lib/lint-ai.py (dev-only; skips with a notice when python3 is missing).
# Usage: test-lint-ai.sh   (run it under `bash` and `/bin/bash`)
# Mutation cases run on `cp -R` copies of ai/ in a mktemp dir passed via --root; the real tree is never changed.
# Prints "PASS|FAIL <case>" plus one line per failed assertion; exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../lib.sh"
REAL_REPO=$REPO_ROOT
LINT="$AI_DIR/lib/lint-ai.py"

if ! command -v python3 >/dev/null 2>&1; then
  echo "SKIP test-lint-ai: python3 not installed (dev-only tool)"
  exit 0
fi

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/lint-ai-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

passes=0
fails=0
case_fails=0
case_no=0
OUT="" RC=0

# ---- assertions ----

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

assert_rc() { # <expected-rc>
  [ "$RC" -eq "$1" ] || fail "exit code $RC, expected $1"
}

assert_line() { # <extended-regex> : some output line matches
  printf '%s\n' "$OUT" | grep -E -q -- "$1" || fail "no output line matching /$1/"
}

assert_no_line() { # <extended-regex> : no output line matches
  if printf '%s\n' "$OUT" | grep -E -q -- "$1"; then
    fail "unexpected output line matching /$1/"
  fi
}

finish_case() { # <name>
  if [ "$case_fails" -eq 0 ]; then
    echo "PASS $1"
    passes=$((passes + 1))
  else
    echo "FAIL $1"
    printf '%s\n' "$OUT" | grep -E '^(FAIL|WARN) ' | sed 's/^/    | /'
    fails=$((fails + 1))
  fi
}

# ---- fixtures ----

# new_root: fresh copy of ai/ (plus the files the cross-tree rules read) under a scratch root; sets ROOT.
new_root() {
  case_no=$((case_no + 1))
  ROOT="$TMP_ROOT/case$case_no"
  mkdir -p "$ROOT"
  cp -R "$AI_DIR" "$ROOT/ai"
}

lint() { # <args...> : runs the linter, sets OUT and RC
  OUT=$(PYTHONDONTWRITEBYTECODE=1 python3 "$LINT" "$@" 2>&1)
  RC=$?
}

# replace_in <file> <awk-program> : rewrite a file through awk
replace_in() {
  local file="$1" prog="$2"
  awk "$prog" "$file" >"$file.new" && mv "$file.new" "$file"
}

begin() { # <name>
  case_fails=0
  CASE="$1"
  new_root
}

# ---- cases ----

begin "real tree: zero FAIL, WARNs allowed"
lint --root "$REAL_REPO"
assert_rc 0
assert_no_line '^FAIL '
assert_line '^OK '
finish_case "$CASE"

begin "real tree: default root is the repo of the script"
lint
assert_rc 0
assert_no_line '^FAIL '
finish_case "$CASE"

begin "real tree: flipped and coding-standards rules report OK, no WARN"
lint --root "$REAL_REPO"
for rule in skill-r-ids skill-evals-dir description-cap claude-md-head cs-file-count cs-pack-size cs-links cs-ids cs-router-table; do
  assert_line "^OK $rule "
  assert_no_line "^(WARN|FAIL|SKIP) $rule "
done
finish_case "$CASE"

begin "inputs that do not exist yet SKIP instead of FAIL"
lint --root "$REAL_REPO"
assert_line '^SKIP generator '
assert_no_line '^FAIL (generator|protected-names)'
finish_case "$CASE"

begin "output lines follow OK|WARN|FAIL|SKIP <rule> <detail>"
lint --root "$REAL_REPO"
bad=$(printf '%s\n' "$OUT" | grep -v -E '^(OK|WARN|FAIL|SKIP) [a-z0-9-]+ .+' || true)
[ -z "$bad" ] || fail "malformed output lines: $bad"
finish_case "$CASE"

begin "mutation: drop an agent's .env block -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '!/resource: ".*\.env/'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-trailing-env .*coder'
finish_case "$CASE"

begin "mutation: .env block not last in an agent -> FAIL"
replace_in "$ROOT/ai/agents/scout.md" \
  '{ print } /resource: "\*.http \*"/ && !done { print "  - { action: shell, resource: \"cat *\", effect: allow }"; done = 1 }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-trailing-env .*scout'
finish_case "$CASE"

begin "mutation: find block differs in one agent -> FAIL"
replace_in "$ROOT/ai/agents/scout.md" '!/resource: "find \*-fls\*"/'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-find-block .*scout'
finish_case "$CASE"

begin "mutation: ast-grep block differs in one agent -> FAIL"
replace_in "$ROOT/ai/agents/scout.md" '!/resource: "ast-grep scan \*"/'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-ast-grep-block .*scout'
finish_case "$CASE"

begin "mutation: add tools: to an agent -> FAIL"
replace_in "$ROOT/ai/agents/scout.md" '{ print } /^mode: / { print "tools:" }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*scout.*tools'
finish_case "$CASE"

begin "mutation: V1 field maxSteps -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '{ print } /^mode: / { print "maxSteps: 5" }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*coder.*maxSteps'
finish_case "$CASE"

begin "mutation: mode outside primary|subagent -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '/^mode: / { print "mode: all"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*coder.*mode'
finish_case "$CASE"

begin "mutation: model outside claude-agent/(opus|sonnet|haiku) -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '/^model: / { print "model: gpt-5"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*coder.*model'
finish_case "$CASE"

begin "mutation: missing required key -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '!/^model: /'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*coder.*model'
finish_case "$CASE"

begin "mutation: multi-line permissions entry -> FAIL"
replace_in "$ROOT/ai/agents/scout.md" \
  '/resource: "ls \*"/ { print "  - { action: shell,"; print "      resource: \"ls *\", effect: allow }"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*scout'
finish_case "$CASE"

begin "mutation: model variant outside low|medium|high|xhigh|max -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '/^model: / { print "model: claude-agent/sonnet#turbo"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*coder.*model'
finish_case "$CASE"

begin "mutation: model without a #variant -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '/^model: / { print "model: claude-agent/sonnet"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*coder.*model'
finish_case "$CASE"

begin "mutation: every allowed variant is accepted"
for variant in low medium high xhigh max; do
  replace_in "$ROOT/ai/agents/coder.md" "/^model: / { print \"model: claude-agent/opus#$variant\"; next } { print }"
  lint --root "$ROOT"
  assert_no_line '^FAIL agent-frontmatter .*coder'
done
finish_case "$CASE"

begin "mutation: claude-agent/haiku with every variant is accepted"
for variant in low medium high xhigh max; do
  replace_in "$ROOT/ai/agents/coder.md" "/^model: / { print \"model: claude-agent/haiku#$variant\"; next } { print }"
  lint --root "$ROOT"
  assert_no_line '^FAIL agent-frontmatter .*coder'
done
finish_case "$CASE"

begin "mutation: unknown model alias claude-agent/haiku5 -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '/^model: / { print "model: claude-agent/haiku5#high"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*coder.*model'
finish_case "$CASE"

begin "mutation: description not a folded > block -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" \
  '/^description:/ { print "description: inline text"; skip = 1; next } skip && /^[a-z]+:/ { skip = 0 } !skip { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*coder.*description'
finish_case "$CASE"

begin "mutation: unknown permissions action -> FAIL"
replace_in "$ROOT/ai/agents/scout.md" '/resource: "ls \*"/ { sub(/action: shell/, "action: bogus") } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*scout.*action'
finish_case "$CASE"

begin "mutation: MCP-style action <server>_<tool> is accepted"
replace_in "$ROOT/ai/agents/scout.md" '/resource: "ls \*"/ { sub(/action: shell/, "action: github_search") } { print }'
lint --root "$ROOT"
assert_no_line '^FAIL agent-frontmatter .*scout'
finish_case "$CASE"

begin "mutation: unknown permissions effect -> FAIL"
replace_in "$ROOT/ai/agents/scout.md" '/resource: "ls \*"/ { sub(/effect: allow/, "effect: maybe") } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*scout'
finish_case "$CASE"

begin "mutation: block-style permissions entry -> FAIL"
replace_in "$ROOT/ai/agents/scout.md" \
  '/resource: "ls \*"/ { print "  - action: shell"; print "    resource: \"ls *\"";
                         print "    effect: allow"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-frontmatter .*scout'
finish_case "$CASE"

begin "mutation: subagent deny missing on a non-conductor -> FAIL"
replace_in "$ROOT/ai/agents/coder.md" '!/action: subagent/'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL agent-subagent-deny .*coder'
finish_case "$CASE"

begin "mutation: skill name != directory -> FAIL"
replace_in "$ROOT/ai/skills/tdd/SKILL.md" '/^name: / { print "name: tdd-renamed"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL skill-name .*tdd'
finish_case "$CASE"

begin "mutation: skill dir with more than 10 files -> FAIL"
for i in 1 2 3 4 5 6 7 8 9 10 11; do : >"$ROOT/ai/skills/tdd/extra$i.md"; done
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL skill-file-count .*tdd'
finish_case "$CASE"

begin "skill dir: dotfiles and SKILL.md are not counted -> no file-count FAIL"
for i in 1 2 3 4 5 6 7 8 9 10; do : >"$ROOT/ai/skills/tdd/extra$i.md"; done
: >"$ROOT/ai/skills/tdd/.DS_Store"
: >"$ROOT/ai/skills/tdd/.hidden"
lint --root "$ROOT"
assert_no_line '^FAIL skill-file-count'
finish_case "$CASE"

begin "mutation: broken relative link -> FAIL"
printf '\nSee [gone](./does-not-exist.md).\n' >>"$ROOT/ai/skills/tdd/SKILL.md"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL links .*does-not-exist'
finish_case "$CASE"

begin "mutation: doc count mismatch -> FAIL"
replace_in "$ROOT/ai/AGENTS.md" '{ sub(/with 10 agents/, "with 9 agents") } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL doc-counts '
finish_case "$CASE"

begin "mutation: model table mismatch -> FAIL"
replace_in "$ROOT/ai/AGENTS.md" '{ sub(/\| architect \|/, "| architect, scout |") } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL doc-models '
finish_case "$CASE"

begin "mutation: R-NN id in a skill -> FAIL"
printf '\nSee R-12.\n' >>"$ROOT/ai/skills/tdd/SKILL.md"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL skill-r-ids .*tdd'
finish_case "$CASE"

begin "mutation: 301-char description in a repo-owned skill -> FAIL"
long=$(printf 'x%.0s' $(seq 1 301))
replace_in "$ROOT/ai/skills/tdd/SKILL.md" \
  "BEGIN { n = 0 } /^description:/ { print \"description: $long\"; skip = 1; next } skip && (/^[a-z-]+:/ || /^---$/) { skip = 0 } !skip { print }"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL description-cap .*tdd'
finish_case "$CASE"

begin "mutation: 300-char description in a repo-owned skill -> no finding"
ok300=$(printf 'x%.0s' $(seq 1 300))
replace_in "$ROOT/ai/skills/tdd/SKILL.md" \
  "/^description:/ { print \"description: $ok300\"; skip = 1; next } skip && (/^[a-z-]+:/ || /^---$/) { skip = 0 } !skip { print }"
lint --root "$ROOT"
assert_no_line '^(WARN|FAIL) description-cap .*tdd'
finish_case "$CASE"

begin "mutation: 301-char description in an upstream-listed skill -> no finding"
replace_in "$ROOT/ai/skills/grilling/SKILL.md" \
  "/^description:/ { print \"description: $long\"; skip = 1; next } skip && (/^[a-z-]+:/ || /^---$/) { skip = 0 } !skip { print }"
lint --root "$ROOT"
assert_rc 0
assert_no_line '^(WARN|FAIL) description-cap .*grilling'
finish_case "$CASE"

begin "mutation: 351-char agent description -> FAIL"
long351=$(printf 'x%.0s' $(seq 1 351))
replace_in "$ROOT/ai/agents/scout.md" \
  "/^description:/ { print \"description: $long351\"; skip = 1; next } skip && (/^[a-z-]+:/ || /^---$/) { skip = 0 } !skip { print }"
lint --root "$ROOT"
assert_line '^FAIL description-cap .*scout'
finish_case "$CASE"

begin "evals/ directory inside a skill dir -> FAIL"
mkdir -p "$ROOT/ai/skills/tdd/evals"
: >"$ROOT/ai/skills/tdd/evals/evals.json"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL skill-evals-dir .*tdd'
finish_case "$CASE"

# protected_fixture: real hook + jsonc copied next to the scratch ai/ tree
protected_fixture() {
  mkdir -p "$ROOT/config/claude/hooks" "$ROOT/config/opencode"
  cp "$REAL_REPO/config/claude/hooks/file-protection.sh" "$ROOT/config/claude/hooks/"
  cp "$REAL_REPO/config/opencode/opencode.jsonc" "$ROOT/config/opencode/"
}

begin "PROTECTED-NAMES parity: real hook and jsonc agree -> no FAIL"
protected_fixture
lint --root "$ROOT"
assert_no_line '^FAIL protected-names'
assert_line '^(OK|WARN) protected-names '
assert_rc 0
finish_case "$CASE"

begin "PROTECTED-NAMES parity: name missing from jsonc -> FAIL"
protected_fixture
replace_in "$ROOT/config/claude/hooks/file-protection.sh" \
  '/^# PROTECTED-NAMES:/ { print "# PROTECTED-NAMES: .env *.http .secrets zz-missing-name"; next } { print }'
lint --root "$ROOT"
assert_line '^FAIL protected-names .*zz-missing-name'
assert_rc 1
finish_case "$CASE"

begin "mutation: drop the Local*Config*.kt read deny from jsonc -> FAIL"
protected_fixture
replace_in "$ROOT/config/opencode/opencode.jsonc" '!/"action": "read".*Local\*Config\*\.kt/'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL protected-names .*read deny.*local\*config\*\.kt'
finish_case "$CASE"

begin "mutation: drop the Local*Config*.kt edit deny from jsonc -> FAIL"
protected_fixture
replace_in "$ROOT/config/opencode/opencode.jsonc" '!/"action": "edit".*Local\*Config\*\.kt/'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL protected-names .*edit deny.*local\*config\*\.kt'
finish_case "$CASE"

begin "mutation: no agent has a Local*Config*.kt shell deny -> WARN, --strict -> FAIL"
protected_fixture
for agent in "$ROOT"/ai/agents/*.md; do replace_in "$agent" '!/Local.*Config.*\.kt/'; done
lint --root "$ROOT"
assert_rc 0
assert_line '^WARN protected-names .*local\*config\*\.kt.*coder'
lint --root "$ROOT" --strict
assert_rc 1
assert_line '^FAIL protected-names .*local\*config\*\.kt'
finish_case "$CASE"

begin "CLAUDE.md head != rules/global.md -> WARN, --strict -> FAIL"
mkdir -p "$ROOT/config/claude"
{ printf 'extra\n'; cat "$ROOT/ai/rules/global.md"; } >"$ROOT/config/claude/CLAUDE.md"
lint --root "$ROOT"
assert_rc 0
assert_line '^WARN claude-md-head '
lint --root "$ROOT" --strict
assert_rc 1
assert_line '^FAIL claude-md-head '
finish_case "$CASE"

begin "CLAUDE.md head equals rules/global.md -> OK"
mkdir -p "$ROOT/config/claude"
{ cat "$ROOT/ai/rules/global.md"; printf '\n## Extra\n- claude-only rule\n'; } >"$ROOT/config/claude/CLAUDE.md"
lint --root "$ROOT"
assert_line '^OK claude-md-head '
finish_case "$CASE"

# ---- coding-standards checks ----

CS="ai/skills/coding-standards"

begin "coding-standards: clean copy -> all five checks OK"
lint --root "$ROOT"
for rule in cs-file-count cs-pack-size cs-links cs-ids cs-router-table; do assert_line "^OK $rule "; done
finish_case "$CASE"

begin "mutation: coding-standards with more than 10 files -> FAIL cs-file-count"
for i in 1 2 3 4 5 6; do : >"$ROOT/$CS/references/extra$i.md"; done
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-file-count '
finish_case "$CASE"

begin "mutation: coding-standards pack over 80 lines -> FAIL cs-pack-size"
for i in $(seq 1 70); do echo "- filler line $i" >>"$ROOT/$CS/references/stack-go.md"; done
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-pack-size .*stack-go.*lines'
finish_case "$CASE"

begin "mutation: coding-standards pack over 4500 bytes -> FAIL cs-pack-size"
head -c 4600 /dev/zero | tr '\0' 'x' | fold -w 90 >>"$ROOT/$CS/references/stack-rust.md"
lint --root "$ROOT"
assert_line '^FAIL cs-pack-size .*stack-rust'
finish_case "$CASE"

begin "mutation: dangling references/ path in coding-standards -> FAIL cs-links"
printf '\nRead `references/stack-zig.md` for Zig.\n' >>"$ROOT/$CS/SKILL.md"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-links .*stack-zig'
finish_case "$CASE"

begin "mutation: broken markdown link in a pack -> FAIL cs-links"
printf '\nSee [gone](./nope.md).\n' >>"$ROOT/$CS/references/stack-go.md"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-links .*stack-go.*nope'
finish_case "$CASE"

begin "mutation: duplicate pack ID across packs -> FAIL cs-ids"
printf -- '- **node-cs-1** — duplicate.\n' >>"$ROOT/$CS/references/stack-go.md"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-ids .*node-cs-1'
finish_case "$CASE"

begin "mutation: pack redefines a core ID -> FAIL cs-ids"
printf -- '- **R4** — redefined.\n' >>"$ROOT/$CS/references/stack-go.md"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-ids .*R4'
finish_case "$CASE"

begin "mutation: duplicate ID inside one pack -> FAIL cs-ids"
printf -- '- **go-cs-1** — again.\n' >>"$ROOT/$CS/references/stack-go.md"
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-ids .*go-cs-1'
finish_case "$CASE"

begin "mutation: router table row differs from ai-stack --table -> FAIL cs-router-table"
replace_in "$ROOT/$CS/SKILL.md" '{ sub(/^go\tgo\.mod/, "go\tgo.work") } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-router-table '
finish_case "$CASE"

begin "mutation: router table missing from SKILL.md -> FAIL cs-router-table"
replace_in "$ROOT/$CS/SKILL.md" '/^```text router-table/ { print "```text"; next } { print }'
lint --root "$ROOT"
assert_rc 1
assert_line '^FAIL cs-router-table '
finish_case "$CASE"

begin "coding-standards: ai-stack missing -> router check SKIPs, no FAIL"
rm "$ROOT/ai/bin/ai-stack"
lint --root "$ROOT"
assert_rc 0
assert_line '^SKIP cs-router-table '
assert_no_line '^FAIL '
finish_case "$CASE"

begin "coding-standards: skill absent -> checks SKIP, no FAIL"
rm -rf "$ROOT/$CS"
lint --root "$ROOT"
assert_no_line '^FAIL cs-'
finish_case "$CASE"

begin "usage: unknown option -> exit 2"
lint --bogus
assert_rc 2
finish_case "$CASE"

begin "usage: --root to a missing dir -> exit 2"
lint --root "$TMP_ROOT/does-not-exist"
assert_rc 2
finish_case "$CASE"

echo "---"
echo "$passes passed, $fails failed"
[ "$fails" -eq 0 ]
