#!/usr/bin/env bash
# Structure test for the lazy-loaded agent/orchestration text (conductor, documenter, scout, orchestration skill).
# Read-only; prints "PASS|FAIL <case>" plus one line per failed assertion; exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../lib.sh"
AGENTS="$AI_DIR/agents"
ORCH="$AI_DIR/skills/orchestration"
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

has() { grep -q -- "$2" "$1"; }

# 1: PR proving moved out of conductor, referenced conditionally
[[ -f "$ORCH/PR-PROVING-FORMAT.md" ]] || fail "PR-PROVING-FORMAT.md missing"
has "$ORCH/PR-PROVING-FORMAT.md" "Download the PR code into" || fail "format lacks the consent question"
has "$ORCH/PR-PROVING-FORMAT.md" "User consented to executing repros" || fail "format lacks the re-dispatch line"
has "$ORCH/PR-PROVING-FORMAT.md" "rm -rf .tmp/review-pr-" || fail "format lacks the cleanup step"
! has "$AGENTS/conductor.md" "Download the PR code into" || fail "conductor still inlines the PR proving text"
has "$AGENTS/conductor.md" "PR-PROVING-FORMAT.md" || fail "conductor lacks the pointer"
has "$AGENTS/conductor.md" "PR proving request" || fail "conductor pointer lacks the trigger block name"
has "$AGENTS/conductor.md" "load the \`orchestration\` skill" || fail "conductor pointer lacks the skill-load instruction"
has "$ORCH/PR-PROVING-FORMAT.md" "FETCH_HEAD" || fail "format lacks the FETCH_HEAD guard"
has "$ORCH/PR-PROVING-FORMAT.md" "headRefOid" || fail "format lacks the headRefOid comparison"
has "$ORCH/PR-PROVING-FORMAT.md" "git check-ignore" || fail "format lacks the check-ignore guard"
has "$ORCH/PR-PROVING-FORMAT.md" "Install no dependencies" || fail "format lacks the no-install guard"
finish "pr-proving"

# 2: tier tables exist once, in conductor.md
! has "$ORCH/SKILL.md" '^| \*\*1\*\* ' || fail "orchestration SKILL.md copies the tier table"
! has "$ORCH/SKILL.md" '^### Tier [23] stage sequence' || fail "orchestration SKILL.md copies the stage sequences"
has "$ORCH/SKILL.md" "conductor.md" || fail "orchestration SKILL.md does not link to conductor.md"
has "$AGENTS/conductor.md" '^| `\[\[LIGHT\]\]` ' || fail "conductor lost the override table"
has "$AGENTS/conductor.md" 'Light Pipeline — Tier 2' || fail "conductor lost the Tier 2 section"
has "$AGENTS/conductor.md" 'Full Pipeline — Tier 3' || fail "conductor lost the Tier 3 section"
finish "tier-tables-once"

# 3: documenter formats moved
[[ -f "$ORCH/DOCUMENTER-FORMAT.md" ]] || fail "DOCUMENTER-FORMAT.md missing"
for h in '#### Environment Variable' '#### Configuration Key' '#### Event / Message' '#### CLI Flag' \
  'Format for `project-patterns.md`' 'Format for `decisions.md`'; do
  has "$ORCH/DOCUMENTER-FORMAT.md" "$h" || fail "DOCUMENTER-FORMAT.md lacks: $h"
  ! has "$AGENTS/documenter.md" "$h" || fail "documenter.md still inlines: $h"
done
has "$ORCH/DOCUMENTER-FORMAT.md" "## Status: DONE" || fail "DOCUMENTER-FORMAT.md lacks the report format"
has "$AGENTS/documenter.md" "DOCUMENTER-FORMAT.md" || fail "documenter lacks the pointer"
has "$AGENTS/documenter.md" "## Status: DONE" || fail "documenter lacks the inline report skeleton"
has "$AGENTS/documenter.md" "### Surface Detected" || fail "documenter skeleton lacks Surface Detected"
has "$AGENTS/documenter.md" "read is rejected" || fail "documenter lacks the read-rejection fallback"
finish "documenter-formats"

# 4: scout loads dev-workflow only for branch/commit/PR tasks, uses ai-fingerprint
! grep -q "MUST use the \`skill\` tool to load \`dev-workflow\` \*\* *to understand" "$AGENTS/scout.md" || fail "unconditional dev-workflow"
grep -i "dev-workflow" "$AGENTS/scout.md" | grep -qi "branch" || fail "scout dev-workflow not tied to branch/commit/PR tasks"
grep -q 'ai-fingerprint' "$AGENTS/scout.md" || fail "scout does not use ai-fingerprint"
for h in '## Scope' '## Files' '## Excerpts' '## Conventions' '## Risks / Unknowns' '## agent_docs candidates'; do
  has "$ORCH/DISCOVER-REPORT-FORMAT.md" "$h" || fail "report format lacks $h"
  has "$ORCH/SCOUT-PROMPT-FORMAT.md" "${h#\#\# }" || fail "scout prompt lacks ${h#\#\# }"
done
finish "scout"

# 5: deployer commit check, dev-workflow summary
has "$AGENTS/deployer.md" "ai-commit-check" || fail "deployer lacks ai-commit-check"
dw="$AI_DIR/skills/dev-workflow/SKILL.md"
sec=$(awk '/^## Branch naming/{p=1;next} /^## Before committing/{p=0} p' "$dw" | grep -c '[^[:space:]-]')
[[ $sec -le 12 ]] || fail "dev-workflow branch+commit sections have $sec non-blank lines"
has "$dw" "ai-commit-check" || fail "dev-workflow lacks ai-commit-check"
finish "deployer-dev-workflow"

[[ $fails -eq 0 ]]
