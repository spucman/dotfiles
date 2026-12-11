#!/usr/bin/env bash
# Static checks for the nitpick skill and its eval corpus: budgets, links, greps, syntax, hygiene.
# No network, no model. Prints one `PASS|FAIL <name>: <detail>` line per check; exit 1 if any FAIL.
#
# Usage: static-checks.sh [--root <repo-root>] [--json]
#   --root  tree to check (default: the repo containing this script); used by test-static.sh on scratch copies
#   --json  print a JSON array instead of text lines
# Env: STATIC_GIT_ROOT  repo whose HEAD holds the reference reviewer.md (default: the real repo, not --root)
set -euo pipefail

# ---------------------------------------------------------------------------
# CONFIG: current user decisions. Change a limit here and nowhere else.
# ---------------------------------------------------------------------------
SKILL_MAX_LINES=175;      SKILL_MAX_BYTES=10000
PASS1_MAX_BYTES=3250
PASS2_MAX_BYTES=5300
PASS3_MAX_BYTES=1750
JVM_MAX_LINES=55;         JVM_MAX_BYTES=3200
SECSCAN_MAX_BYTES=5000
PROVE_CORE_MAX_BYTES=1500
PROVE_EXEC_MAX_BYTES=2200
DESC_MAX_CHARS=300
RULES_EX_MAX_LINES=26;    RULES_EX_MAX_BYTES=1000
GETTING_MAX_LINES=80;     GETTING_MAX_BYTES=5500
CONTRIB_MAX_LINES=76;     CONTRIB_MAX_BYTES=8800
AGENTS_MAX_LINES=101
CS_PACK_MAX_LINES=80;     CS_PACK_MAX_BYTES=4500   # coding-standards packs (lint-ai.py cs-pack-size)
REVIEWER_BODY_MAX_LINES=36
LOAD_NONJVM_MAX_BYTES=24000
LOAD_JVM_MAX_BYTES=26090
SKILL_DIR_FILE_COUNT=9
JVM_RULE_COUNT=9
REVIEWER_PERMISSIONS=113
REVIEWER_FROZEN_HEAD_LINES=44
PROTECTED_HEADINGS=(
  "## Scope"
  "## Severity Classification"
  "## Pass Checkpoint Template"
  "## Pass 4: Review Rules (§18)"
  "## Final Review Output Structure"
)
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
ROOT="$REAL_ROOT"
JSON=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || { echo "--root needs a directory" >&2; exit 2; }; ROOT="$(cd "$2" && pwd)"; shift 2 ;;
    --json) JSON=1; shift ;;
    -h|--help) sed -n '2,9p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
GIT_ROOT="${STATIC_GIT_ROOT:-$REAL_ROOT}"

SKILL_DIR="$ROOT/ai/skills/nitpick"
REFS="$SKILL_DIR/references"
SKILL_MD="$SKILL_DIR/SKILL.md"
EVALS="$ROOT/ai/evals/nitpick"
SCEN="$EVALS/scenarios"
REVIEWER="$ROOT/ai/agents/reviewer.md"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/nitpick-static.XXXXXX")"
cleanup() { [ -n "${TMP:-}" ] && [ -d "$TMP" ] && rm -rf "$TMP"; }
trap cleanup EXIT

R_STATUS=(); R_NAME=(); R_DETAIL=()
FAILS=0
record() { # status name detail
  R_STATUS+=("$1"); R_NAME+=("$2"); R_DETAIL+=("$3")
  [ "$1" = FAIL ] && FAILS=$((FAILS + 1))
  return 0
}
ok() { record PASS "$1" "$2"; }
bad() { record FAIL "$1" "$2"; }
verdict() { # name condition(0=true) detail
  if [ "$2" -eq 0 ]; then ok "$1" "$3"; else bad "$1" "$3"; fi
}

bytes() { echo $(($(wc -c <"$1"))); }
lines() { echo $(($(wc -l <"$1"))); }
commas() { awk -v n="$1" 'BEGIN{s=n; o=""; while(length(s)>3){o="," substr(s,length(s)-2) o; s=substr(s,1,length(s)-3)} print s o}'; }
first_hits() { head -3 | tr '\n' '|' | sed 's/|$//'; }

# ---- per-file budgets -------------------------------------------------------
budget() { # label file max_lines|- max_bytes|-
  local label="$1" f="$2" ml="$3" mb="$4" l b st=0 d
  if [ ! -f "$f" ]; then bad "budget:$label" "missing $f"; return; fi
  l="$(lines "$f")"; b="$(bytes "$f")"
  d="$l lines, $b B (max"
  [ "$ml" != "-" ] && d="$d $ml lines"
  [ "$mb" != "-" ] && d="$d $mb B"
  d="$d)"
  if [ "$ml" != "-" ] && [ "$l" -gt "$ml" ]; then st=1; fi
  if [ "$mb" != "-" ] && [ "$b" -gt "$mb" ]; then st=1; fi
  verdict "budget:$label" "$st" "$d"
}
budget SKILL.md "$SKILL_MD" "$SKILL_MAX_LINES" "$SKILL_MAX_BYTES"
if [ -f "$SKILL_MD" ]; then
  dlen="$(awk 'NR==1&&/^---$/{f=1;next} f&&/^---$/{exit} f' "$SKILL_MD" | python3 -c 'import re, sys
t = sys.stdin.read()
m = re.search(r"^description:[ \t]*[>|]?[-+]?[ \t]*\n?((?:[ \t]+.*\n?)*|.*)", t, re.M)
print(len(" ".join(m.group(1).split())) if m else -1)')"
  verdict "budget:description" "$([ "$dlen" -ge 1 ] && [ "$dlen" -le "$DESC_MAX_CHARS" ]; echo $?)" "$dlen chars (max $DESC_MAX_CHARS)"
else
  bad "budget:description" "missing $SKILL_MD"
fi
budget pass-1 "$REFS/pass-1-quick-checks.md" - "$PASS1_MAX_BYTES"
budget pass-2 "$REFS/pass-2-deep-analysis.md" - "$PASS2_MAX_BYTES"
budget pass-3 "$REFS/pass-3-patterns.md" - "$PASS3_MAX_BYTES"
budget stack-jvm "$REFS/stack-jvm.md" "$JVM_MAX_LINES" "$JVM_MAX_BYTES"
budget security-scan "$REFS/security-scan.md" - "$SECSCAN_MAX_BYTES"
budget prove-core "$REFS/prove-core.md" - "$PROVE_CORE_MAX_BYTES"
budget prove-exec "$REFS/prove-exec.md" - "$PROVE_EXEC_MAX_BYTES"
budget review-rules.example "$REFS/review-rules.example.md" "$RULES_EX_MAX_LINES" "$RULES_EX_MAX_BYTES"
budget GETTING-STARTED "$ROOT/ai/GETTING-STARTED.md" "$GETTING_MAX_LINES" "$GETTING_MAX_BYTES"
budget CONTRIBUTION "$ROOT/ai/CONTRIBUTION.md" "$CONTRIB_MAX_LINES" "$CONTRIB_MAX_BYTES"
budget ai/AGENTS.md "$ROOT/ai/AGENTS.md" "$AGENTS_MAX_LINES" -

if [ -f "$REVIEWER" ]; then
  body="$(awk 'c>=2{n++} /^---$/{c++} END{print n+0}' "$REVIEWER")"
  verdict "budget:reviewer-body" "$([ "$body" -le "$REVIEWER_BODY_MAX_LINES" ]; echo $?)" "$body lines after frontmatter (max $REVIEWER_BODY_MAX_LINES)"
else
  bad "budget:reviewer-body" "missing $REVIEWER"
fi

# ---- load sums ----------------------------------------------------------------
# clean review: SKILL.md + passes + prove-core. Critical-candidate review: also prove-exec (read only then).
sum=0; missing=""
for f in "$SKILL_MD" "$REFS/pass-1-quick-checks.md" "$REFS/pass-2-deep-analysis.md" \
         "$REFS/pass-3-patterns.md" "$REFS/prove-core.md" "$REFS/prove-exec.md"; do
  if [ -f "$f" ]; then
    case "$f" in */prove-exec.md) esum=$(bytes "$f") ;; *) sum=$((sum + $(bytes "$f"))) ;; esac
  else missing="$missing $f"; fi
done
if [ -n "$missing" ]; then
  for c in load:non-jvm load:jvm load:critical-non-jvm load:critical-jvm; do bad "$c" "missing$missing"; done
else
  jvmb=$(bytes "$REFS/stack-jvm.md" 2>/dev/null || echo 0)
  verdict "load:non-jvm" "$([ "$sum" -le "$LOAD_NONJVM_MAX_BYTES" ]; echo $?)" "$sum B (max $LOAD_NONJVM_MAX_BYTES)"
  verdict "load:jvm" "$([ $((sum + jvmb)) -le "$LOAD_JVM_MAX_BYTES" ]; echo $?)" "$((sum + jvmb)) B (max $LOAD_JVM_MAX_BYTES)"
  verdict "load:critical-non-jvm" "$([ $((sum + esum)) -le "$LOAD_NONJVM_MAX_BYTES" ]; echo $?)" "$((sum + esum)) B incl. prove-exec (max $LOAD_NONJVM_MAX_BYTES)"
  verdict "load:critical-jvm" "$([ $((sum + esum + jvmb)) -le "$LOAD_JVM_MAX_BYTES" ]; echo $?)" "$((sum + esum + jvmb)) B incl. prove-exec (max $LOAD_JVM_MAX_BYTES)"
fi

# prove-exec is lazy: SKILL.md must tie it to a Critical candidate on the line that links it
if [ -f "$SKILL_MD" ]; then
  lz="$(grep -F 'references/prove-exec.md' "$SKILL_MD" | grep -c 'Critical candidate' || true)"
  verdict "lazy:prove-exec" "$([ "$lz" -ge 1 ]; echo $?)" "$([ "$lz" -ge 1 ] && echo "SKILL.md reads prove-exec.md only with a Critical candidate" || echo "SKILL.md does not tie prove-exec.md to a Critical candidate")"
fi

# ---- file count and links -------------------------------------------------------
n="$(find "$SKILL_DIR" -type f | wc -l | tr -d ' ')"
verdict "files:count" "$([ "$n" -eq "$SKILL_DIR_FILE_COUNT" ]; echo $?)" "$n files (expected $SKILL_DIR_FILE_COUNT)"

if [ -f "$SKILL_MD" ]; then
  unresolved=""
  while IFS= read -r ref; do
    [ -f "$SKILL_DIR/$ref" ] || unresolved="$unresolved $ref"
  done < <(grep -Eo 'references/[A-Za-z0-9._-]+\.[A-Za-z]+' "$SKILL_MD" | sort -u)
  verdict "links:resolve" "$([ -z "$unresolved" ]; echo $?)" "${unresolved:+unresolved:$unresolved}$([ -n "$unresolved" ] || echo "all references/ links in SKILL.md resolve")"

  unlinked=""
  if [ -d "$REFS" ]; then
    for f in "$REFS"/*; do
      b="$(basename "$f")"
      [ "$b" = "review-rules.example.md" ] && continue
      grep -Fq "references/$b" "$SKILL_MD" || unlinked="$unlinked $b"
    done
  fi
  verdict "links:orphans" "$([ -z "$unlinked" ]; echo $?)" "${unlinked:+not linked from SKILL.md:$unlinked}$([ -n "$unlinked" ] || echo "every references/ file is linked or is review-rules.example.md")"
else
  bad "links:resolve" "missing SKILL.md"; bad "links:orphans" "missing SKILL.md"
fi

# ---- greps ----------------------------------------------------------------------
expect_none() { # name pattern path...
  local name="$1" pat="$2"; shift 2
  local hits; hits="$(grep -rEn -- "$pat" "$@" 2>/dev/null || true)"
  if [ -z "$hits" ]; then ok "$name" "0 matches"
  else bad "$name" "$(echo "$hits" | wc -l | tr -d ' ') matches: $(echo "$hits" | first_hits)"; fi
}
expect_none "grep:no-caps-words" 'MUST|NEVER|ALWAYS|CRITICAL' "$SKILL_DIR"

box="$(grep -rEn -- '- \[ \]' "$SKILL_DIR" 2>/dev/null || true)"
nbox="$(printf '%s' "$box" | grep -c . || true)"
nbox_out="$(printf '%s' "$box" | grep -vc "^$SKILL_MD:" || true)"
if [ "$nbox" -eq 3 ] && [ "$nbox_out" -eq 0 ]; then ok "grep:checkboxes" "3 verdict-template lines, all in SKILL.md"
else bad "grep:checkboxes" "$nbox lines, $nbox_out outside SKILL.md (expected 3, all in SKILL.md): $(echo "$box" | first_hits)"; fi

expect_none "grep:tool-tokens" 'CLAUDE_SKILL_DIR|SKILLBASE|\$ARGUMENTS|context: fork|allowed-tools' "$SKILL_DIR"
expect_none "grep:neutral-passes" '@Transactional|module-info|Objects\.equals|MDC|src/main|\*Dto|java\.util' \
  "$REFS/pass-1-quick-checks.md" "$REFS/pass-2-deep-analysis.md" "$REFS/pass-3-patterns.md"

outside="$(grep -rlE '300 lines|600 lines' "$SKILL_DIR" 2>/dev/null | grep -v "/references/stack-jvm.md$" || true)"
verdict "grep:size-numbers-only-in-jvm" "$([ -z "$outside" ]; echo $?)" "${outside:+found outside stack-jvm.md: $(echo "$outside" | first_hits)}$([ -n "$outside" ] || echo "only stack-jvm.md carries the size thresholds")"

gk="$(grep -Eo '\*\.gradle\.kts' "$REFS/stack-jvm.md" 2>/dev/null | wc -l | tr -d ' ')"
verdict "grep:gradle-kts-once" "$([ "$gk" -eq 1 ]; echo $?)" "$gk occurrences in stack-jvm.md (expected 1)"

jr="$(grep -Ec '^- \*\*jvm-[0-9]+\*\*' "$REFS/stack-jvm.md" 2>/dev/null || true)"
verdict "grep:jvm-rule-lines" "$([ "$jr" -eq "$JVM_RULE_COUNT" ]; echo $?)" "$jr rule lines (expected $JVM_RULE_COUNT)"

expect_none "grep:no-r-ids" '(^|[^A-Za-z0-9])R-[0-9]+' "$ROOT/ai/skills"

# the report's Scope line template is defined once in nitpick; pr-review must repeat it verbatim
PR_MD="$ROOT/ai/skills/pr-review/SKILL.md"
if [ -f "$SKILL_MD" ] && [ -f "$PR_MD" ]; then
  nscope="$(grep -E '^Scope: ran ' "$SKILL_MD" | sort -u)"
  pscope="$(grep -E '^Scope: ran ' "$PR_MD" | sort -u)"
  verdict "scope:pr-review-matches-nitpick" "$([ -n "$nscope" ] && [ "$nscope" = "$pscope" ]; echo $?)" \
    "$([ -n "$nscope" ] && [ "$nscope" = "$pscope" ] && echo "Scope line identical in both skills" || echo "differs or missing: nitpick [$nscope] pr-review [$pscope]")"
else
  bad "scope:pr-review-matches-nitpick" "missing nitpick or pr-review SKILL.md"
fi

# ---- headings -------------------------------------------------------------------
if [ -f "$SKILL_MD" ]; then
  miss=""
  for h in "${PROTECTED_HEADINGS[@]}"; do grep -Fxq -- "$h" "$SKILL_MD" || miss="$miss [$h]"; done
  verdict "headings:protected" "$([ -z "$miss" ]; echo $?)" "${miss:+missing:$miss}$([ -n "$miss" ] || echo "${#PROTECTED_HEADINGS[@]} protected headings present")"

  # headings other files refer to, extracted from their text
  has_heading() { grep -Eiq "^#{1,4} $1\$" "$SKILL_MD"; } # case-insensitive, exact name
  bad_refs=""; n_refs=0
  PR="$ROOT/ai/skills/pr-review/SKILL.md"
  while IFS= read -r name; do
    [ -z "$name" ] && continue; n_refs=$((n_refs + 1))
    has_heading "$(printf '%s' "$name" | sed 's/[][\.*^$()+?{|]/\\&/g')" || bad_refs="$bad_refs [pr-review: $name]"
  done < <(grep -Eo '"[A-Z][A-Za-z ]*"' "$PR" 2>/dev/null | tr -d '"' | grep -E 'Structure|Classification|Scope' || true)
  if grep -Eiq 'severity classification' "$PR" 2>/dev/null; then
    n_refs=$((n_refs + 1)); has_heading 'Severity Classification' || bad_refs="$bad_refs [pr-review: severity classification]"
  fi
  if grep -Eq 'nitpick. Pass 4' "$PR" 2>/dev/null; then
    n_refs=$((n_refs + 1)); grep -Eq '^## Pass 4' "$SKILL_MD" || bad_refs="$bad_refs [pr-review: Pass 4]"
  fi
  for f in "$REFS/security-scan.md" "$REFS/prove-core.md" "$REFS/prove-exec.md"; do
    [ -f "$f" ] || continue
    while IFS= read -r name; do
      [ -z "$name" ] && continue; n_refs=$((n_refs + 1))
      has_heading "$name" || bad_refs="$bad_refs [$(basename "$f"): $name]"
    done < <(sed -nE 's/.*see the ([A-Za-z ]+) section of SKILL\.md.*/\1/p' "$f")
  done
  verdict "headings:referenced" "$([ -z "$bad_refs" ] && [ "$n_refs" -gt 0 ]; echo $?)" "${bad_refs:+unresolved:$bad_refs}$([ -n "$bad_refs" ] || echo "$n_refs references from pr-review, security-scan, prove-core, prove-exec resolve")"
else
  bad "headings:protected" "missing SKILL.md"; bad "headings:referenced" "missing SKILL.md"
fi

# banned phrases, assembled so this file does not match itself
p1="doc ga"; p2="other revie"; p3="Your Focus Ar"
hits="$(grep -rn -e "${p1}ps" -e "${p2}wer" -e "${p3}ea" "$ROOT/ai" "$ROOT/agent_docs" 2>/dev/null || true)"
verdict "grep:banned-phrases" "$([ -z "$hits" ]; echo $?)" "${hits:+$(echo "$hits" | first_hits)}$([ -n "$hits" ] || echo "0 matches in ai/ and agent_docs/")"

# ---- syntax ---------------------------------------------------------------------
if jq . "$EVALS/evals.json" >/dev/null 2>"$TMP/jq.err"; then ok "syntax:evals.json" "jq parses"
else bad "syntax:evals.json" "$(head -1 "$TMP/jq.err")"; fi

shbad=""; shn=0
while IFS= read -r f; do
  shn=$((shn + 1)); bash -n "$f" 2>/dev/null || shbad="$shbad ${f#"$ROOT"/}"
done < <({ find "$EVALS" -type f -name '*.sh'; for i in install-opencode.sh install-claude-code.sh; do [ -f "$ROOT/ai/$i" ] && echo "$ROOT/ai/$i"; done; } | sort)
verdict "syntax:bash-n" "$([ -z "$shbad" ]; echo $?)" "${shbad:+syntax errors:$shbad}$([ -n "$shbad" ] || echo "$shn scripts parse")"

if [ -f "$REVIEWER" ]; then
  awk 'NR==1&&/^---$/{f=1;next} f&&/^---$/{exit} f' "$REVIEWER" >"$TMP/fm.yml"
  if cnt="$(python3 -c 'import re, sys
n = 0; perm = False
for ln in open(sys.argv[1]):
    if re.match(r"[A-Za-z_][\w-]*:", ln):
        perm = ln.startswith("permissions:")
        v = ln.split(":", 1)[1].strip()
        if v and v[0] in "[{" and v[-1] != {"[": "]", "{": "}"}[v[0]]: sys.exit("unclosed flow value: " + ln.strip())
    elif perm and ln.strip():
        if not re.match(r"\s+- \{.*\}\s*$", ln): sys.exit("bad permissions entry: " + ln.strip())
        n += 1
print(n)' "$TMP/fm.yml" 2>"$TMP/py.err")"; then
    verdict "syntax:reviewer-frontmatter" "$([ "$cnt" -eq "$REVIEWER_PERMISSIONS" ]; echo $?)" "parses, $cnt permissions (expected $REVIEWER_PERMISSIONS)"
  else
    bad "syntax:reviewer-frontmatter" "$(head -1 "$TMP/py.err")"
  fi
  if git -C "$GIT_ROOT" show HEAD:ai/agents/reviewer.md >"$TMP/reviewer.head" 2>/dev/null; then
    head -n "$REVIEWER_FROZEN_HEAD_LINES" "$REVIEWER" >"$TMP/rev.now"
    head -n "$REVIEWER_FROZEN_HEAD_LINES" "$TMP/reviewer.head" >"$TMP/rev.old"
    if cmp -s "$TMP/rev.now" "$TMP/rev.old"; then ok "reviewer:frozen-head" "first $REVIEWER_FROZEN_HEAD_LINES lines equal HEAD"
    else bad "reviewer:frozen-head" "first $REVIEWER_FROZEN_HEAD_LINES lines differ from HEAD: $(diff "$TMP/rev.old" "$TMP/rev.now" | grep -m1 '^[<>]' | cut -c1-80)"; fi
  else
    bad "reviewer:frozen-head" "git show HEAD:ai/agents/reviewer.md failed in $GIT_ROOT"
  fi
else
  bad "syntax:reviewer-frontmatter" "missing reviewer.md"; bad "reviewer:frozen-head" "missing reviewer.md"
fi

# ---- eval-corpus hygiene ----------------------------------------------------------
hint="$(grep -rniE 'truth|seeded|decoy' "$SCEN" --exclude=truth.md 2>/dev/null || true)"
verdict "corpus:hint-words" "$([ -z "$hint" ]; echo $?)" "${hint:+$(echo "$hint" | wc -l | tr -d ' ') matches: $(echo "$hint" | cut -c1-140 | first_hits)}$([ -n "$hint" ] || echo "none outside truth.md")"

sec="$(grep -rEn 'ghp_[A-Za-z0-9]{36}|AKIA[0-9A-Z]{16}|sk-[A-Za-z0-9]{20,}' "$ROOT/ai/evals" 2>/dev/null || true)"
verdict "corpus:no-secrets" "$([ -z "$sec" ]; echo $?)" "${sec:+$(echo "$sec" | cut -d: -f1,2 | first_hits)}$([ -n "$sec" ] || echo "0 secret-shaped strings")"

# size scenario: build the fixture, compare wc -l with truth.md
TRUTH="$SCEN/size/truth.md"
if [ ! -f "$TRUTH" ]; then
  bad "corpus:size-line-counts" "missing $TRUTH"
else
  exact="$(grep -E '^B1 [0-9]' "$TRUTH" | head -1)"
  grep -E '^\| (B|D)[0-9]+ \|' "$TRUTH" >"$TMP/idrows.txt" 2>/dev/null || true
  FX="$TMP/size-fixture"
  if ! "$EVALS/make-fixture.sh" size "$FX" >"$TMP/mk.out" 2>&1; then
    bad "corpus:size-line-counts" "make-fixture failed: $(tail -1 "$TMP/mk.out")"
  else
    diffs=""; checked=0
    awk -F'|' '{i=$2; f=$3; gsub(/ /,"",i); gsub(/^ +| +$/,"",f); gsub(/`/,"",f); sub(/:[0-9]+$/,"",f); print i "\t" f}' \
      "$TMP/idrows.txt" >"$TMP/idpairs.txt"
    while IFS=$'\t' read -r id file; do
      want=""
      if [[ "$exact" =~ (^|[\ ,])$id\ ([0-9][0-9,]*) ]]; then want="${BASH_REMATCH[2]//,/}"; fi
      [ -n "$want" ] || { diffs="$diffs $id(no expected count)"; continue; }
      if [ ! -f "$FX/$file" ]; then diffs="$diffs $id($file missing)"; continue; fi
      got="$(lines "$FX/$file")"; checked=$((checked + 1))
      [ "$got" = "$want" ] || diffs="$diffs $id(got $got want $want)"
    done <"$TMP/idpairs.txt"
    verdict "corpus:size-line-counts" "$([ -z "$diffs" ] && [ "$checked" -gt 0 ]; echo $?)" "${diffs:+mismatch:$diffs}$([ -n "$diffs" ] || echo "$checked files match truth.md")"
  fi
fi

# ---- doc cross-checks -------------------------------------------------------------
# Every `≤N lines|KB|B` quoted in these docs must be a configured cap. Superseded caps ("from ≤…") are skipped.
kb() { awk -v b="$1" 'BEGIN{v=b/1000; if (v==int(v)) printf "%d", v; else printf "%.1f", v}'; }
ALLOWED_LINES="|$SKILL_MAX_LINES|$JVM_MAX_LINES|$AGENTS_MAX_LINES|$CS_PACK_MAX_LINES|$GETTING_MAX_LINES|$CONTRIB_MAX_LINES|$RULES_EX_MAX_LINES|$REVIEWER_BODY_MAX_LINES|"
ALLOWED_KB="|$(kb "$SKILL_MAX_BYTES")|$(kb "$JVM_MAX_BYTES")|$(kb "$CS_PACK_MAX_BYTES")|$(kb "$GETTING_MAX_BYTES")|$(kb "$CONTRIB_MAX_BYTES")|"
ALLOWED_B="|$(commas "$LOAD_JVM_MAX_BYTES")|$(commas "$LOAD_NONJVM_MAX_BYTES")|$(commas "$SECSCAN_MAX_BYTES")|$(commas "$SKILL_MAX_BYTES")|"
crosscheck() { # label file required-string...
  local label="$1" f="$2"; shift 2
  local bad_lines="" req_miss="" s
  if [ ! -f "$f" ]; then bad "docs:$label" "missing $f"; return; fi
  for s in "$@"; do grep -Fq -- "$s" "$f" || req_miss="$req_miss [$s]"; done
  while IFS=: read -r ln text; do
    case "$text" in *"from ≤"*) continue ;; esac
    while IFS= read -r tok; do
      num="$(echo "$tok" | sed -E 's/^≤ ?([0-9][0-9,.]*) ?(lines|KB|B)$/\1/')"
      unit="$(echo "$tok" | sed -E 's/^≤ ?([0-9][0-9,.]*) ?(lines|KB|B)$/\2/')"
      case "$unit" in
        lines) allowed="$ALLOWED_LINES" ;;
        KB) allowed="$ALLOWED_KB" ;;
        B) allowed="$ALLOWED_B" ;;
        *) continue ;;
      esac
      case "$allowed" in *"|$num|"*) ;; *) bad_lines="$bad_lines [$ln: $tok]" ;; esac
    done < <(echo "$text" | grep -Eo '≤ ?[0-9][0-9,.]* ?(lines|KB|B)\b' || true)
  done < <(grep -n '≤' "$f" || true)
  local detail=""
  [ -n "$bad_lines" ] && detail="caps not in config:$bad_lines "
  [ -n "$req_miss" ] && detail="${detail}missing expected:$req_miss"
  [ -z "$detail" ] && detail="caps match config"
  verdict "docs:$label" "$([ -z "$bad_lines" ] && [ -z "$req_miss" ]; echo $?)" "$detail"
}
crosscheck "decisions.md" "$ROOT/agent_docs/decisions.md" \
  "≤$SKILL_MAX_LINES lines / ≤$(kb "$SKILL_MAX_BYTES") KB" "≤$(commas "$LOAD_JVM_MAX_BYTES") B"
crosscheck "AGENTS.md" "$ROOT/ai/AGENTS.md" \
  "≤$SKILL_MAX_LINES lines / ≤$(kb "$SKILL_MAX_BYTES") KB" "≤$JVM_MAX_LINES lines / ≤$(kb "$JVM_MAX_BYTES") KB"
crosscheck "CONTRIBUTION.md" "$ROOT/ai/CONTRIBUTION.md" \
  "≤$AGENTS_MAX_LINES lines" "≤$GETTING_MAX_LINES lines / ≤$(kb "$GETTING_MAX_BYTES") KB" \
  "≤$CONTRIB_MAX_LINES lines / ≤$(kb "$CONTRIB_MAX_BYTES") KB"

# ---- output -----------------------------------------------------------------------
if [ "$JSON" -eq 1 ]; then
  for i in "${!R_NAME[@]}"; do
    jq -nc --arg s "${R_STATUS[$i]}" --arg n "${R_NAME[$i]}" --arg d "${R_DETAIL[$i]}" '{status:$s,name:$n,detail:$d}'
  done | jq -s '.'
else
  for i in "${!R_NAME[@]}"; do echo "${R_STATUS[$i]} ${R_NAME[$i]}: ${R_DETAIL[$i]}"; done
  echo "--- ${#R_NAME[@]} checks, $FAILS failed"
fi
[ "$FAILS" -eq 0 ]
