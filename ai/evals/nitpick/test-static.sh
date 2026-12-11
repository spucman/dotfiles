#!/usr/bin/env bash
# Negative tests for static-checks.sh: each case mutates a scratch copy of ai/ and agent_docs/ and
# expects the named check to flip to FAIL. Case 0 expects the unmutated copy to give the same result
# as the real tree (all checks PASS if the real tree passes).
#
# Usage: test-static.sh      exit 0 = every case behaved as expected
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
CHECKS="$SCRIPT_DIR/static-checks.sh"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/nitpick-test-static.XXXXXX")"
trap '[ -d "$TMP" ] && rm -rf "$TMP"' EXIT

# Cases are independent (own scratch copy, own result files), so they run as background jobs, JOBS at a time;
# results are printed in case order afterwards. TEST_STATIC_JOBS=1 gives the serial behavior.
JOBS="${TEST_STATIC_JOBS:-4}"
case "$JOBS" in ''|*[!0-9]*|0) JOBS=4 ;; esac
RUNNING=0
CASES=()

PASSED=0; FAILED=0
FIRST_BYTE_PAD="$(printf 'x%.0s' $(seq 1 300))"

# in-place edit helper (python3 is a dev dependency; no perl): pyedit <file> <python statement on s, using FROM/TO env>
pyedit() {
  python3 -c 'import os, re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
exec(sys.argv[2])
open(p, "w", encoding="utf-8").write(s)' "$1" "$2"
}
sub() { FROM="$2" TO="$3" pyedit "$1" 's = s.replace(os.environ["FROM"], os.environ["TO"], 1)'; }
SK="ai/skills/nitpick"

# mutation functions: cwd is the scratch root
m_caps()        { echo "You MUST read everything." >>"$SK/references/pass-1-quick-checks.md"; }
m_skill_bytes() { printf '\n%s\n' "$FIRST_BYTE_PAD" >>"$SK/SKILL.md"; }
m_skill_lines() { for _ in $(seq 1 30); do echo "x" >>"$SK/SKILL.md"; done; }
m_second_kts()  { echo "Also matches *.gradle.kts files." >>"$SK/references/stack-jvm.md"; }
m_heading()     { pyedit "$SK/SKILL.md" 's = re.sub(r"^## Severity Classification\n", "", s, flags=re.M)'; }
m_link()        { sub "$SK/SKILL.md" "references/pass-2-deep-analysis.md" "references/pass-2-gone.md"; }
m_extra_file()  { echo x >"$SK/references/extra.md"; }
m_desc_long()   { sub "$SK/SKILL.md" "Triggers:" "$(printf 'x%.0s' $(seq 1 60)) Triggers:"; }
m_exec_eager()  { sub "$SK/SKILL.md" "only with a Critical candidate" "always"; }
m_exec_missing() { rm "$SK/references/prove-exec.md"; }
m_checkbox()    { echo "- [ ] stray item" >>"$SK/references/pass-1-quick-checks.md"; }
m_tool_token()  { echo 'Read $ARGUMENTS first.' >>"$SK/references/pass-3-patterns.md"; }
m_neutral()     { echo 'Check @Transactional.' >>"$SK/references/pass-2-deep-analysis.md"; }
m_size_nums()   { echo 'Over 300 lines flag it.' >>"$SK/references/pass-1-quick-checks.md"; }
m_tenth_rule()  { echo '- **jvm-10** — Flag a thing.' >>"$SK/references/stack-jvm.md"; }
m_load_sum()    { for _ in $(seq 1 40); do echo "$FIRST_BYTE_PAD" >>"$SK/references/pass-2-deep-analysis.md"; done; }
m_rev_head()    { sub ai/agents/reviewer.md "mode: subagent" "mode: primary"; }
m_rev_body()    { for _ in $(seq 1 10); do echo "line" >>ai/agents/reviewer.md; done; }
m_rev_perm()    { pyedit ai/agents/reviewer.md 's = re.sub(r"^  - \{ action: subagent[^\n]*\n", "", s, count=1, flags=re.M)'; }
m_rev_yaml()    { sub ai/agents/reviewer.md "mode: subagent" "mode: [subagent"; }
m_evals_json()  { echo "{ broken" >ai/evals/nitpick/evals.json; }
m_bash_syntax() { echo "if then fi (" >>ai/evals/nitpick/run-matrix.sh; }
m_hint_word()   { echo "this is the decoy" >>ai/evals/nitpick/scenarios/core/prompt.txt; }
m_secret()      { printf 'token ghp_%s\n' "$(printf 'a%.0s' $(seq 1 36))" >>ai/evals/nitpick/scenarios/core/prompt.txt; }
m_size_fixture() {
  local f; f="$(find ai/evals/nitpick/scenarios/size -name ReportService.java | head -1)"
  echo "// extra" >>"$f"
}
m_doc_decisions() { sub agent_docs/decisions.md "≤26,090 B" "≤27,000 B"; }
m_doc_agents()    { sub ai/AGENTS.md "≤175 lines" "≤170 lines"; }
m_doc_contrib()   { sub ai/CONTRIBUTION.md "≤101 lines" "≤99 lines"; }
m_contrib_bytes() { printf '\n' >>ai/CONTRIBUTION.md; for _ in $(seq 1 30); do echo "$FIRST_BYTE_PAD" >>ai/CONTRIBUTION.md; done; }
m_r_id()          { echo "See R-12 for details." >>"$SK/references/pass-2-deep-analysis.md"; }
m_r_id_other()    { echo "Apply R-7 here." >>ai/skills/coding-standards/SKILL.md; }
m_scope_line()    { sub ai/skills/pr-review/SKILL.md "Scope: ran [items]; skipped [items]" "Scope: ran [items]"; }
m_banned()        { echo "Your Focus Ar""ea" >>ai/README.md; }

# throttle: batch of JOBS background jobs, then wait for all of them
launch() { # command...
  "$@" &
  RUNNING=$((RUNNING + 1))
  if [ "$RUNNING" -ge "$JOBS" ]; then wait; RUNNING=0; fi
}

# job body: writes $TMP/res.<idx> (verdict lines) and $TMP/verdict.<idx> (ok|bad); never fails the shell
case_job() { # idx label expected-check mutation-fn
  local idx="$1" label="$2" check="$3" fn="$4" work out status=0
  work="$TMP/work-$idx"
  mkdir -p "$work"
  cp -R "$REAL_ROOT/ai" "$REAL_ROOT/agent_docs" "$work/"
  ( cd "$work" && "$fn" )
  out="$(STATIC_GIT_ROOT="$REAL_ROOT" "$CHECKS" --root "$work" 2>&1)" || status=$?
  if [ "$status" -ne 0 ] && printf '%s\n' "$out" | grep -q "^FAIL $check:"; then
    echo "ok   $label -> FAIL $check" >"$TMP/res.$idx"; echo ok >"$TMP/verdict.$idx"
  else
    { echo "BAD  $label: expected FAIL $check (exit $status)"
      printf '%s\n' "$out" | grep '^FAIL' | sed 's/^/       /' || true; } >"$TMP/res.$idx"
    echo bad >"$TMP/verdict.$idx"
  fi
  rm -rf "$work"
}

run_case() { # label expected-check mutation-fn
  CASES+=("$1")
  launch case_job "${#CASES[@]}" "$1" "$2" "$3"
}

# the real tree's own result decides case 0
real_job() {
  local st=0
  "$CHECKS" >"$TMP/real.out" 2>&1 || st=$?
  echo "$st" >"$TMP/real.status"
}

# case 0 job: an unmutated copy
copy_job() {
  local work="$TMP/work-base" st=0
  mkdir -p "$work"; cp -R "$REAL_ROOT/ai" "$REAL_ROOT/agent_docs" "$work/"
  STATIC_GIT_ROOT="$REAL_ROOT" "$CHECKS" --root "$work" >"$TMP/copy.out" 2>&1 || st=$?
  echo "$st" >"$TMP/copy.status"
  rm -rf "$work"
}

launch real_job
launch copy_job

run_case "MUST word in a pass file"        "grep:no-caps-words"           m_caps
run_case "SKILL.md grown past byte cap"    "budget:SKILL.md"              m_skill_bytes
run_case "SKILL.md grown past line cap"    "budget:SKILL.md"              m_skill_lines
run_case "second *.gradle.kts"             "grep:gradle-kts-once"         m_second_kts
run_case "protected heading deleted"       "headings:protected"           m_heading
run_case "referenced heading deleted"      "headings:referenced"          m_heading
run_case "broken references/ link"         "links:resolve"                m_link
run_case "orphan reference file"           "links:orphans"                m_extra_file
run_case "tenth file in skill dir"         "files:count"                  m_extra_file
run_case "description over 300 chars"      "budget:description"           m_desc_long
run_case "prove-exec read unconditionally" "lazy:prove-exec"              m_exec_eager
run_case "prove-exec removed"              "links:resolve"                m_exec_missing
run_case "stray checkbox"                  "grep:checkboxes"              m_checkbox
run_case "tool token"                      "grep:tool-tokens"             m_tool_token
run_case "JVM word in a neutral pass"      "grep:neutral-passes"          m_neutral
run_case "size threshold outside the pack" "grep:size-numbers-only-in-jvm" m_size_nums
run_case "tenth jvm rule"                  "grep:jvm-rule-lines"          m_tenth_rule
run_case "non-JVM load sum over cap"       "load:non-jvm"                 m_load_sum
run_case "JVM load sum over cap"           "load:jvm"                     m_load_sum
run_case "reviewer frozen head edited"     "reviewer:frozen-head"         m_rev_head
run_case "reviewer body grown"             "budget:reviewer-body"         m_rev_body
run_case "reviewer permission removed"     "syntax:reviewer-frontmatter"  m_rev_perm
run_case "reviewer frontmatter broken"     "syntax:reviewer-frontmatter"  m_rev_yaml
run_case "evals.json broken"               "syntax:evals.json"            m_evals_json
run_case "shell syntax error"              "syntax:bash-n"                m_bash_syntax
run_case "hint word in scenario"           "corpus:hint-words"            m_hint_word
run_case "secret-shaped string"            "corpus:no-secrets"            m_secret
run_case "size fixture line count off"     "corpus:size-line-counts"      m_size_fixture
run_case "decisions.md cap changed"        "docs:decisions.md"            m_doc_decisions
run_case "AGENTS.md cap changed"           "docs:AGENTS.md"               m_doc_agents
run_case "CONTRIBUTION.md cap changed"     "docs:CONTRIBUTION.md"         m_doc_contrib
run_case "CONTRIBUTION.md grown"           "budget:CONTRIBUTION"          m_contrib_bytes
run_case "R-NN id in a nitpick reference"  "grep:no-r-ids"               m_r_id
run_case "R-NN id in another skill"        "grep:no-r-ids"               m_r_id_other
run_case "pr-review Scope line differs"    "scope:pr-review-matches-nitpick" m_scope_line
run_case "banned phrase"                   "grep:banned-phrases"          m_banned

wait

real_status="$(cat "$TMP/real.status")"
copy_status="$(cat "$TMP/copy.status")"
if [ "$copy_status" -eq "$real_status" ] && [ "$(grep -c '^FAIL' "$TMP/copy.out" || true)" -eq "$(grep -c '^FAIL' "$TMP/real.out" || true)" ]; then
  echo "ok   unmutated copy behaves like the real tree (exit $real_status)"; PASSED=$((PASSED + 1))
else
  echo "BAD  unmutated copy differs from the real tree"; FAILED=$((FAILED + 1))
fi

i=1
while [ "$i" -le "${#CASES[@]}" ]; do
  cat "$TMP/res.$i"
  if [ "$(cat "$TMP/verdict.$i")" = ok ]; then PASSED=$((PASSED + 1)); else FAILED=$((FAILED + 1)); fi
  i=$((i + 1))
done

echo "--- $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
