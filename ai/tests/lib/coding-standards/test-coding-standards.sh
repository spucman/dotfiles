#!/usr/bin/env bash
# Structure test for ai/skills/coding-standards: file set, rule IDs, router table, pack IDs, no stale links.
# Read-only; prints "PASS|FAIL <case>" plus one line per failed assertion; exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../lib.sh"
SKILL_DIR="$AI_DIR/skills/coding-standards"
CORE="$SKILL_DIR/SKILL.md"
fails=0
case_fails=0

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

finish() { # case-name
  if [[ $case_fails -eq 0 ]]; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi
  case_fails=0
}

# 1: exact file set
actual=$(cd "$SKILL_DIR" && find . -type f ! -name '.*' | sort | tr '\n' ' ')
expected="./SKILL.md ./references/project-override.example.md ./references/stack-go.md ./references/stack-jvm.md ./references/stack-node.md ./references/stack-rust.md "
[[ "$actual" == "$expected" ]] || fail "file set: got '$actual'"
finish "file-set"

# 2: core defines its rules and delegates R1/R2/R3/R6
for id in R4 R5 R7 R8 R12 R13 R14 R15; do
  grep -q "\*\*$id\*\*" "$CORE" || fail "core lacks **$id**"
done
for id in R1 R2 R3 R6; do
  grep -q "$id.*BY TOOL\|BY TOOL.*$id" "$CORE" || fail "core does not mark $id as pack/BY TOOL"
done
if grep -n "Java only\|MDC\|try-with-resources\|checkstyle.xml" "$CORE" | grep -v "BY TOOL"; then
  fail "jvm-only rule text in core"
fi
finish "core-rules"

# 3: jvm pack
jvm="$SKILL_DIR/references/stack-jvm.md"
for id in jvm-cs-1 jvm-cs-2 jvm-cs-3; do
  grep -q "\*\*$id\*\*" "$jvm" || fail "jvm pack lacks $id"
done
grep -qi "jvm-cs-3.*Kotlin\|Kotlin.*jvm-cs-3" "$jvm" || fail "jvm-cs-3 not marked N/A for Kotlin"
finish "jvm-pack"

# 4: pack IDs unique across the skill
dups=$(grep -rhoE '^- \*\*(jvm|node|go|rust)-cs-[0-9]+\*\*' "$SKILL_DIR/references" | sort | uniq -d)
[[ -z "$dups" ]] || fail "duplicate pack ids: $dups"
for pack in jvm node go rust; do
  grep -q "^- \*\*$pack-cs-1\*\*" "$SKILL_DIR/references/stack-$pack.md" || fail "$pack pack lacks $pack-cs-1"
done
finish "pack-ids"

# 5: router table equals ai-stack --table
table=$(bash "$AI_DIR/bin/ai-stack" --table)
block=$(awk '/^```text router-table$/{f=1; next} f && /^```$/{exit} f' "$CORE")
[[ -n "$block" && "$block" == "$table" ]] || fail "router table differs from ai-stack --table"
finish "router-table"

# 6: no stale links, no hyphenated R-NN ids
stale=$(grep -rnE "(reference|examples)\.md" "$AI_DIR" --include='*.md' --include='*.sh' --include='*.py' \
  --exclude-dir=evals --exclude-dir=tests --exclude=README.md --exclude-dir=agent_docs \
  | grep -v "skills/ast-grep\|rule_reference\|references/" || true)
[[ -z "$stale" ]] || fail "stale links: $stale"
rn=$(grep -rnE "\bR-[0-9]+" "$SKILL_DIR" "$AI_DIR/skills/impl-protocol" || true)
[[ -z "$rn" ]] || fail "R-NN ids: $rn"
finish "no-stale"

# 7: protocol and agents describe selection
grep -q "ai-stack --files" "$AI_DIR/skills/impl-protocol/SKILL.md" || fail "impl-protocol lacks ai-stack --files"
grep -q "ai-stack --files" "$AI_DIR/agents/coder.md" || fail "coder lacks ai-stack --files"
grep -q "CODING-STANDARDS.md" "$AI_DIR/skills/impl-protocol/SKILL.md" || fail "impl-protocol lacks override file"
grep -q "OFF (project)" "$AI_DIR/skills/impl-protocol/SKILL.md" || fail "impl-protocol lacks STOP statuses"
grep -q "core only" "$AI_DIR/skills/impl-protocol/SKILL.md" || fail "impl-protocol lacks core-only path"
grep -q "core only" "$AI_DIR/agents/coder.md" || fail "coder lacks core-only path"
grep -q "P-CS" "$CORE" || fail "STOP gate lacks P-CS ids"
grep -q "N/A — <reason>" "$CORE" || fail "STOP gate lacks N/A status"
finish "protocol"

[[ $fails -eq 0 ]]
