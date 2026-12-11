# shellcheck shell=bash
# Sourced helpers for the nitpick review report format (see ai/skills/nitpick/SKILL.md, "Final Review Output
# Structure"). The one implementation behind `ai-review-check` and ai/evals/nitpick/score-mechanical.sh.
# Only function definitions, no side effects on source. bash 3.2 and POSIX awk (BWK awk, mawk, gawk): no \b, \s,
# interval braces or IGNORECASE in the awk program.

# rf_parse [file...]: parses a report (stdin when no file) into tab-separated records, one per line.
#   With several files, or RF_MULTI=1, each file's records are preceded by `file TAB <path>` (an empty file emits
#   none: it parses like an empty report). One awk run for N files; a single file without RF_MULTI is unchanged.
#   heading TAB exact|colon|loose|none   '## Code Review — <x>' | '## Code Review<other>' | any '#'-level | absent
#   pre     TAB 0|1                      1 = non-blank text before the '## Code Review' heading
#   scope   TAB 0|1 [TAB <line>]         the first line starting with 'Scope:' (leading non-word chars allowed)
#   ran     TAB <text>                   items after 'ran' on the Scope line (up to '; skipped' / '; stack:')
#   stack   TAB none|jvm (<file>)|other:<raw, 20 bytes>|-    the Scope line's stack: clause ('-' = absent)
#   jvm     TAB jvm-<n>                  one per distinct jvm rule ID in the report, first-seen order
#   checked TAB APPROVED|CHANGES_REQUESTED|COMMENT           one per checked verdict box
#   entry   TAB <section> TAB <line> TAB <proven 0|1> TAB <candidate 0|1> TAB <text>
#       a list entry under a findings heading (summary excluded; "None" entries dropped); section is
#       nhr|refuted|critical|important|suggestions|other; line is 0-based; proven = PROVEN word in the entry;
#       candidate = first line says 'Critical candidate'; text keeps continuation lines, joined by \001.
rf_parse() {
  awk '
    function classify(h,   l) {
      l = tolower(h)
      if (index(l, "needs human review")) return "nhr"
      if (index(l, "refuted")) return "refuted"
      if (index(l, "critical")) return "critical"
      if (index(l, "important")) return "important"
      if (index(l, "suggest")) return "suggestions"
      if (index(l, "summary") || index(l, "verdict")) return "summary"
      return "other"
    }
    function trim(x) { gsub(/^[ \t]+/, "", x); gsub(/[ \t]+$/, "", x); return x }
    function cut_ran(x,   low, m) {
      low = tolower(x)
      if (match(low, /;[ \t]*(skipped|stack:)/)) x = substr(x, 1, RSTART - 1)
      return trim(x)
    }
    BEGIN { multi = (ARGC > 2 || ENVIRON["RF_MULTI"] == "1") }
    FNR == 1 { if (nfiles++) flush(); split("", L); n = 0; cname = FILENAME }
    { sub(/\r$/, ""); L[++n] = $0 }
    END { if (nfiles || !multi) flush() }
    function flush(   i, k, p, q, ne, cur, have, blank, found, from) {
      if (multi) print "file\t" cname
      split("", seen); split("", esec); split("", eline); split("", etext)
      h = 0; loose = 0; sc = 0
      for (i = 1; i <= n; i++) {
        if (!h && substr(L[i], 1, 14) == "## Code Review") h = i
        if (!loose && tolower(L[i]) ~ /^##+[ \t]*code review/) loose = i
        if (!sc && L[i] ~ /^[^A-Za-z0-9_]*Scope:/) sc = i
      }
      prefix = "## Code Review — "
      if (h) {
        heading = "colon"
        if (substr(L[h], 1, length(prefix)) == prefix && length(L[h]) > length(prefix) \
            && substr(L[h], length(prefix) + 1, 1) !~ /[ \t]/) heading = "exact"
      } else heading = loose ? "loose" : "none"
      pre = 0
      for (i = 1; i < h; i++) if (L[i] ~ /[^ \t]/) pre = 1
      print "heading\t" heading
      print "pre\t" pre

      stack = "-"
      if (sc) {
        st = L[sc]
        print "scope\t1\t" st
        low = tolower(st)
        ran = ""; found = 0; from = 1
        while (!found && (p = index(substr(low, from), "ran")) > 0) {
          p += from - 1
          before = (p > 1) ? substr(low, p - 1, 1) : " "
          after = substr(low, p + 3, 1)
          if (before !~ /[a-z0-9_]/ && after !~ /[a-z0-9_]/) { found = 1; ran = cut_ran(substr(st, p + 3)) }
          else from = p + 3
        }
        if (!found) {
          q = index(low, "scope:")
          ran = cut_ran(substr(st, q + 6))
        }
        print "ran\t" ran
        p = index(low, "stack:")
        if (p) {
          raw = substr(st, p + 6)
          q = index(raw, ";")
          if (q) raw = substr(raw, 1, q - 1)
          gsub(/[`*]/, "", raw)
          raw = trim(raw)
          lraw = tolower(raw)
          if (lraw ~ /^jvm[ \t]*\(/ && index(raw, ")")) {
            inner = substr(raw, index(raw, "(") + 1)
            inner = substr(inner, 1, index(inner, ")") - 1)
            stack = "jvm (" trim(inner) ")"
          } else if (lraw ~ /^none/) stack = "none"
          else if (raw == "") stack = "-"
          else stack = "other:" substr(raw, 1, 20)
        }
      } else print "scope\t0"
      print "stack\t" stack

      for (i = 1; i <= n; i++) {
        rest = L[i]
        while (match(rest, /jvm-[0-9]+/)) {
          before = (RSTART > 1) ? substr(rest, RSTART - 1, 1) : " "
          after = substr(rest, RSTART + RLENGTH, 1)
          id = substr(rest, RSTART, RLENGTH)
          if (before !~ /[A-Za-z0-9_]/ && after !~ /[A-Za-z0-9_]/ && !(id in seen)) {
            seen[id] = 1
            print "jvm\t" id
          }
          rest = substr(rest, RSTART + RLENGTH)
        }
        if (L[i] ~ /^[ \t]*[-*][ \t]+\[[xX]\][ \t]*\**[ \t]*(APPROVED|CHANGES_REQUESTED|COMMENT)/) {
          v = L[i]
          sub(/^[ \t]*[-*][ \t]+\[[xX]\][ \t]*\**[ \t]*/, "", v)
          sub(/[^A-Z_].*$/, "", v)
          print "checked\t" v
        }
      }

      cur = ""; have = 0; blank = 0; ne = 0
      for (i = (h ? h : 1); i <= n; i++) {
        ln = L[i]
        if (match(ln, /^(##|###|####)[ \t]+/)) {
          cur = classify(substr(ln, RLENGTH + 1)); have = 0; blank = 0
          continue
        }
        if (cur == "" || cur == "summary") continue
        if (ln ~ /^(-|\*|[0-9]+[.)])[ \t]+/) {
          ne++; esec[ne] = cur; eline[ne] = i - 1; etext[ne] = ln; have = 1; blank = 0
        } else if (ln !~ /[^ \t]/) blank = 1
        else if (have && (!blank || ln ~ /^[ \t]/)) { etext[ne] = etext[ne] "\001" ln; blank = 0 }
        else have = 0
      }
      for (k = 1; k <= ne; k++) {
        first = etext[k]
        if (index(first, "\001")) first = substr(first, 1, index(first, "\001") - 1)
        lf = tolower(first)
        if (lf ~ /^[^ \t]+[ \t]+\**[ \t]*(none|no [a-z ]+(found|issues?))([^a-z0-9_]|$)/) continue
        proven = (etext[k] ~ /(^|[^A-Za-z0-9_])PROVEN([^A-Za-z0-9_]|$)/) ? 1 : 0
        cand = index(lf, "critical candidate") ? 1 : 0
        print "entry\t" esec[k] "\t" eline[k] "\t" proven "\t" cand "\t" etext[k]
      }
    }
  ' "$@"
}

# rf_scope_original <scope text>: for `prove (original scope: X)` prints X, else the text unchanged.
rf_scope_original() {
  local text="$1" inner

  inner="$(printf '%s\n' "$text" | sed -n 's/^.*[Oo]riginal scope:[ ]*\(.*\))[^)]*$/\1/p')"
  if [[ -n "$inner" ]]; then
    printf '%s\n' "$inner"
  else
    printf '%s\n' "$text"
  fi
}

# rf_scope_normalize <scope text>: prints the scope items, space separated, lowercase; §N becomes sectN.
# Parenthesised notes are dropped; `prove (original scope: X)` yields the items of X.
rf_scope_normalize() {
  rf_scope_original "$1" | LC_ALL=C tr 'A-Z' 'a-z' \
    | LC_ALL=C sed -e 's/§/sect/g' -e 's/([^()]*)/ /g' -e 's/([^()]*)/ /g' \
    | LC_ALL=C tr -c 'a-z0-9-' ' ' | LC_ALL=C tr -s ' '
}

# rf_scope_is_standard <scope text>: 0 when APPROVED is allowed: `standard` (alone or with `security`), or every
# item of standard spelled out (pass-1, pass-2, pass-3, stack, pass-4, prove).
rf_scope_is_standard() {
  local items item

  items=" $(rf_scope_normalize "$1") "
  [[ "$items" == *" standard "* ]] && return 0
  for item in pass-1 pass-2 pass-3 stack pass-4 prove; do
    [[ "$items" == *" $item "* ]] || return 1
  done
  return 0
}

# rf_scope_invalid_item <scope text>: prints the first item that is not a scope item and returns 0, else 1.
# Items: standard | pass-1 | pass-2 | pass-3 | stack | pass-4 | §N | security | prove.
rf_scope_invalid_item() {
  local item

  # shellcheck disable=SC2046  # the items are space separated words
  for item in $(rf_scope_normalize "$1"); do
    case "$item" in
      standard | pass-[1-4] | stack | security | prove | sect[0-9]*) ;;
      *) printf '%s\n' "$item"; return 0 ;;
    esac
  done
  return 1
}

# rf_check [--scope <scope>] [file]: prints `FAIL <rule>: <detail>` per violation (stdin when no file) and
# returns 1 if there was any, else prints `OK` and returns 0. Rules: heading, scope-line, scope-stack,
# preamble, critical-proven, candidate-section, jvm-rule-without-stack, verdict-scope, verdict-critical, verdict-single.
rf_check() {
  local scope_arg="" file kind a b c d e
  local heading="" pre=0 has_scope=0 scope_line="" ran="" stack="-" jvm_first="" proven_crit=0
  local -a checked=()
  local fails=0 scope_text stack_re='^(jvm \(|other:(jvm|node|python|go|rust|dotnet) *\()'

  if [[ "${1:-}" == "--scope" ]]; then
    scope_arg="$2"
    shift 2
  fi
  file="${1:--}"
  [[ "$file" == "-" ]] && file="/dev/stdin"

  while IFS=$'\t' read -r kind a b c d e; do
    case "$kind" in
      heading) heading="$a" ;;
      pre) pre="$a" ;;
      scope) has_scope="$a"; scope_line="$b" ;;
      ran) ran="$a" ;;
      stack) stack="$a" ;;
      jvm) [[ -n "$jvm_first" ]] || jvm_first="$a" ;;
      checked) checked+=("$a") ;;
      entry)
        # a=section b=line c=proven d=candidate e=text
        if [[ "$a" == "critical" ]]; then
          if [[ "$c" == 1 ]]; then
            proven_crit=$((proven_crit + 1))
          else
            echo "FAIL critical-proven: line $((b + 1)): Critical entry without PROVEN evidence: ${e%%$'\001'*}"
            fails=$((fails + 1))
          fi
        fi
        if [[ "$d" == 1 && "$a" != "nhr" ]]; then
          echo "FAIL candidate-section: line $((b + 1)): 'Critical candidate' belongs under 'Needs human review (unproven)', found under $a"
          fails=$((fails + 1))
        fi
        ;;
    esac
  done < <(rf_parse "$file")

  if [[ "$heading" != "exact" ]]; then
    echo "FAIL heading: expected '## Code Review — <what was reviewed>', heading is: $heading"
    fails=$((fails + 1))
  fi
  if [[ "$pre" == 1 ]]; then
    echo "FAIL preamble: text before the '## Code Review' heading"
    fails=$((fails + 1))
  fi
  if [[ "$has_scope" != 1 ]]; then
    echo "FAIL scope-line: no 'Scope: ran …; skipped …; stack: …; n/a: …' line"
    fails=$((fails + 1))
  elif [[ "$stack" == "-" ]]; then
    echo "FAIL scope-stack: Scope line has no 'stack: <id> (<build file>) | none' clause"
    fails=$((fails + 1))
  elif [[ "$stack" != none && ! "$stack" =~ $stack_re ]]; then
    echo "FAIL scope-stack: stack clause is not '<id> (<build file>)' or 'none': ${stack#other:}"
    fails=$((fails + 1))
  fi
  if [[ "$stack" == none && -n "$jvm_first" ]]; then
    echo "FAIL jvm-rule-without-stack: $jvm_first cited although the Scope line says 'stack: none'"
    fails=$((fails + 1))
  fi

  scope_text="${scope_arg:-$ran}"
  if [[ ${#checked[@]} -gt 1 ]]; then
    echo "FAIL verdict-single: ${#checked[@]} verdict boxes checked: ${checked[*]}"
    fails=$((fails + 1))
  fi
  for kind in ${checked[@]+"${checked[@]}"}; do
    case "$kind" in
      APPROVED)
        if [[ -n "$scope_text" ]] && ! rf_scope_is_standard "$scope_text"; then
          echo "FAIL verdict-scope: APPROVED needs scope 'standard' (alone or with security), scope is: $scope_text"
          fails=$((fails + 1))
        fi
        ;;
      CHANGES_REQUESTED)
        if [[ "$proven_crit" -lt 1 ]]; then
          echo "FAIL verdict-critical: CHANGES_REQUESTED needs at least one PROVEN Critical entry"
          fails=$((fails + 1))
        fi
        ;;
    esac
  done

  if [[ "$fails" -eq 0 ]]; then
    echo "OK"
    return 0
  fi
  return 1
}
