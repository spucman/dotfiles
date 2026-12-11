#!/usr/bin/env bash
# Blocks read/write/edit/search of sensitive files (.env, .http, .secrets, Local*Config*.kt)
# Read|Edit|Write|MultiEdit: .tool_input.file_path
# NotebookEdit: .tool_input.notebook_path
# Grep: .tool_input.path, .tool_input.glob
# Glob: .tool_input.pattern, .tool_input.path
# Bash: .tool_input.command, checked per command segment (pure bash + jq, fail closed):
#   1. Gate: a `$` or backtick outside single quotes, `<(`, `>(`, `<<`, an unbalanced quote or a
#      backslash-newline skips the per-segment logic; the whole command gets the full-token check.
#   2. The command is split on ; && || | |& & and newline outside quotes, then tokenized
#      quote-aware (no eval). Redirect targets (`< f`, `<f`, `>> f`, `2> f`, `&> f`) are paths.
#   3. Leading VAR=value tokens are checked. The command word decides the check:
#      grep/egrep/fgrep/rg/ast-grep/sg get the search-pattern exemption, everything else
#      (env, sudo, bash -c, xargs, docker, podman, compose, cat, ...) gets the full-token check.
#   4. Search commands: only the pattern source (first operand, -e/--regexp, -p/--pattern,
#      -r/--rewrite for ast-grep run, --inline-rules) is exempt. Files, -f/--file, redirects,
#      --include/--exclude/-g/--glob values (blocked if they contain .env/.secrets/.http) and all
#      other operands/values are checked. An option outside the known tables fails closed.
#   5. Full-token check: tokens are split on whitespace and ; | & < > ( ) = : , quotes and
#      backticks; each token is matched against the protected names. docker/podman never get the
#      exemption (e.g. -v ./.env:/x, --mount source=.env, --env-file).
# Names are matched case-insensitively (case-insensitive filesystems); malformed input is blocked.
# Grep .tool_input.glob and Glob .tool_input.pattern use the glob check (.env*, **/*.secrets blocked).
# Gate path also checks a copy with quotes and backslashes removed (.e"n"v, .e\nv).
# PROTECTED-NAMES: .env .env.* *.env *.env.* *.http .secrets *.secrets local*config*.kt
# (machine-readable list for ai/lib/lint-ai.py parity with opencode.jsonc and the agent files; keep in sync with is_protected)
# Gap: recursive Grep/Glob that never names the file (e.g. path=dir, pattern=**/*.kt) is not blocked.
# Gap: Bash check is best-effort; shell globs (cat .e*), `grep -r KEY .` over a directory, variables,
#      encoded names and brace expansion (cat .{env}) are not detected.

if ! command -v jq >/dev/null 2>&1; then
  echo "Blocked: file-protection hook requires jq, which is not installed" >&2
  exit 2
fi

set -f
input=$(cat)

if ! printf '%s' "$input" | jq -e . >/dev/null 2>&1 \
  || ! tool=$(printf '%s' "$input" | jq -r '.tool_name // empty') \
  || [[ -z "$tool" ]]; then
  echo "Blocked: file-protection hook could not parse tool input" >&2
  exit 2
fi

case "$tool" in
  Read|Edit|Write|MultiEdit) filter='.tool_input.file_path // empty' ;;
  NotebookEdit) filter='.tool_input.notebook_path // empty' ;;
  Grep) filter='.tool_input.path // empty'; glob_filter='.tool_input.glob // empty' ;;
  Glob) filter='.tool_input.path // empty'; glob_filter='.tool_input.pattern // empty' ;;
  Bash) filter='.tool_input.command // empty' ;;
  *) exit 0 ;;
esac

name=""

is_template() {
  [[ "$name" == *.template || "$name" == *.example ]]
}

is_protected() {
  is_template && return 1

  # .env files
  [[ "$name" == .env.* || "$name" == *.env ]] && return 0

  # *.env.* files
  [[ "$name" == *.env.* ]] && return 0

  # .http files
  [[ "$name" == *.http ]] && return 0

  # .secrets files
  [[ "$name" == .secrets || "$name" == *.secrets ]] && return 0

  # Local*Config*.kt (e.g. LocalConfig.kt, LocalDBConfigDB.kt); name is lowercased
  [[ "$name" == local*config*.kt ]] && return 0

  return 1
}

block_file() {
  if [[ "$tool" == Bash ]]; then
    echo "Blocked: command references protected file \"$1\"" >&2
  else
    echo "Blocked: reading or writing protected file \"$1\"" >&2
  fi
  exit 2
}

lowercase() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

# Full-token check: split on whitespace, shell separators, quotes, '=', ':' and ','.
check_str() {
  local IFS=$' \t\r\n;|&<>()=:,"\'`'
  local -a parts lowered
  local i
  parts=($1)
  lowered=($(lowercase "$1"))
  for i in "${!parts[@]}"; do
    name="${lowered[$i]##*/}"
    is_protected && block_file "${parts[$i]}"
  done
}

# Glob option values (--include, -g, ...): blocked if they mention a protected suffix anywhere.
check_glob() {
  case "$(lowercase "$1")" in
    *.env*|*.secrets*|*.http*) block_file "$1" ;;
  esac
  check_str "$1"
}

# Gate: true if the command needs the whole-command full-token check instead of per-segment logic.
needs_full() {
  local s="$1" i=0 n=${#1} c next state=none
  case "$s" in
    *'<('*|*'>('*|*'<<'*) return 0 ;;
  esac
  while ((i < n)); do
    c="${s:i:1}"
    case "$state" in
      sq) [[ "$c" == "'" ]] && state=none ;;
      dq)
        case "$c" in
          '"') state=none ;;
          '`') return 0 ;;
          '$') return 0 ;;
          '\')
            next="${s:i+1:1}"
            [[ "$next" == $'\n' ]] && return 0
            [[ "$next" == '"' || "$next" == '\' ]] && i=$((i + 1))
            ;;
        esac
        ;;
      none)
        case "$c" in
          "'") state=sq ;;
          '"') state=dq ;;
          '`') return 0 ;;
          '$') return 0 ;;
          '\')
            next="${s:i+1:1}"
            [[ -z "$next" || "$next" == $'\n' ]] && return 0
            i=$((i + 1))
            ;;
        esac
        ;;
    esac
    i=$((i + 1))
  done
  [[ "$state" != none ]]
}

# Option tables for the search commands (space-delimited long names, character sets for short options).
# Kinds: flag, opt (optional =value), pat (pattern source, exempt), patfile (file of patterns),
# path (file), glob (glob), val (value consumed and checked).
load_tables() {
  T_POSPAT=1
  T_LONG_OPT=" "
  T_LONG_PATH=" "
  T_SHORT_PATH=""
  T_SHORT_GLOB=""
  case "$1" in
    grep)
      T_LONG_FLAG=" recursive dereference-recursive ignore-case no-ignore-case invert-match word-regexp line-regexp count files-with-matches files-without-match only-matching quiet silent no-messages line-number with-filename no-filename null null-data text initial-tab byte-offset extended-regexp fixed-strings basic-regexp perl-regexp line-buffered binary no-group-separator unix-byte-offsets help version "
      T_LONG_OPT=" color colour "
      T_LONG_PAT=" regexp "
      T_LONG_PATFILE=" file "
      T_LONG_PATH=" exclude-from "
      T_LONG_GLOB=" include exclude exclude-dir "
      T_LONG_VAL=" after-context before-context context max-count directories devices label binary-files group-separator "
      T_SHORT_FLAG="abcEFGHhIiLlnoPqRrsTUuVvwxyZz0123456789"
      T_SHORT_PAT="e"
      T_SHORT_PATFILE="f"
      T_SHORT_VAL="ABCDdm"
      ;;
    rg)
      T_LONG_FLAG=" hidden no-ignore no-ignore-vcs no-ignore-dot no-ignore-parent no-ignore-global no-ignore-exclude no-ignore-messages no-ignore-files unrestricted follow no-follow ignore-case smart-case case-sensitive fixed-strings word-regexp line-regexp invert-match count count-matches files-with-matches files-without-match only-matching quiet line-number no-line-number column no-column with-filename no-filename heading no-heading json null pretty vimgrep stats no-stats text no-text binary no-binary multiline no-multiline multiline-dotall pcre2 no-pcre2 trim no-trim glob-case-insensitive no-glob-case-insensitive no-config no-messages one-file-system crlf no-crlf null-data passthru search-zip no-search-zip block-buffered line-buffered no-unicode unicode mmap no-mmap include-zero auto-hybrid-regex no-auto-hybrid-regex max-columns-preview no-max-columns-preview require-git no-require-git sort-files no-context-separator debug trace help version "
      T_LONG_PAT=" regexp "
      T_LONG_PATFILE=" file "
      T_LONG_PATH=" ignore-file "
      T_LONG_GLOB=" glob iglob "
      T_LONG_VAL=" type type-not after-context before-context context max-count max-columns threads max-depth maxdepth encoding replace type-add type-clear sort sortr colors color path-separator dfa-size-limit regex-size-limit max-filesize engine context-separator field-context-separator field-match-separator "
      T_SHORT_FLAG=".0abcFHhIiLlNnopPqSsUuVvwxz"
      T_SHORT_PAT="e"
      T_SHORT_PATFILE="f"
      T_SHORT_GLOB="g"
      T_SHORT_VAL="ABCdEjMmrTt"
      ;;
    astrun|astscan)
      T_POSPAT=0
      T_LONG_FLAG=" follow interactive update-all stdin help version "
      T_LONG_OPT=" json "
      T_LONG_PATFILE=" "
      T_LONG_GLOB=" globs "
      T_SHORT_FLAG="iUhV"
      T_SHORT_PATFILE=""
      T_SHORT_VAL="ABCj"
      if [[ "$1" == astrun ]]; then
        T_LONG_PAT=" pattern rewrite "
        T_LONG_VAL=" lang selector strictness context after before threads color no-ignore "
        T_SHORT_PAT="pr"
        T_SHORT_VAL="lABCj"
      else
        T_LONG_PAT=" inline-rules "
        T_LONG_PATH=" rule config "
        T_LONG_VAL=" format report-style filter context after before threads color no-ignore "
        T_SHORT_PAT=""
        T_SHORT_PATH="rc"
      fi
      ;;
  esac
}

# Sets kind (flag|opt|pat|patfile|path|glob|val|"") for a long option name.
classify_long() {
  kind=""
  [[ "$T_LONG_FLAG" == *" $1 "* ]] && kind=flag
  [[ "$T_LONG_OPT" == *" $1 "* ]] && kind=opt
  [[ "$T_LONG_PAT" == *" $1 "* ]] && kind=pat
  [[ "$T_LONG_PATFILE" == *" $1 "* ]] && kind=patfile
  [[ "$T_LONG_PATH" == *" $1 "* ]] && kind=path
  [[ "$T_LONG_GLOB" == *" $1 "* ]] && kind=glob
  [[ "$T_LONG_VAL" == *" $1 "* ]] && kind=val
  return 0
}

# Sets kind for a short option character.
classify_short() {
  kind=""
  [[ "$T_SHORT_FLAG" == *"$1"* ]] && kind=flag
  [[ "$T_SHORT_PAT" == *"$1"* ]] && kind=pat
  [[ "$T_SHORT_PATFILE" == *"$1"* ]] && kind=patfile
  [[ "$T_SHORT_PATH" == *"$1"* ]] && kind=path
  [[ "$T_SHORT_GLOB" == *"$1"* ]] && kind=glob
  [[ "$T_SHORT_VAL" == *"$1"* ]] && kind=val
  return 0
}

# Applies the check for an option value of the given kind; sets pat_set.
apply_value() {
  case "$1" in
    pat) pat_set=1 ;;
    patfile) pat_set=1; check_str "$2" ;;
    glob) check_glob "$2" ;;
    *) check_str "$2" ;;
  esac
}

# Parses the arguments of a search command starting at token index $1.
# Returns 1 if anything is uncertain (unknown option, missing value): caller falls back to full check.
parse_search() {
  local i=$1 n=${#toks[@]} t name val has cl j c rest end_opts=0 pat_set=0
  local -a pos=()
  while ((i < n)); do
    t="${toks[$i]}"
    if [[ "${tokredir[$i]}" == 1 ]]; then
      check_str "$t"
    elif ((end_opts)) || [[ "$t" != -* || "$t" == - ]]; then
      pos+=("$t")
    elif [[ "$t" == -- ]]; then
      end_opts=1
    elif [[ "$t" == --* ]]; then
      name="${t#--}"
      has=0
      val=""
      if [[ "$name" == *=* ]]; then
        val="${name#*=}"
        name="${name%%=*}"
        has=1
      fi
      classify_long "$name"
      case "$kind" in
        flag) ((has)) && return 1 ;;
        opt) ((has)) && check_str "$val" ;;
        pat|patfile|path|glob|val)
          if ((!has)); then
            ((i + 1 < n)) || return 1
            [[ "${tokredir[$((i + 1))]}" == 1 ]] && return 1
            i=$((i + 1))
            val="${toks[$i]}"
          fi
          apply_value "$kind" "$val"
          ;;
        *) return 1 ;;
      esac
    else
      cl="${t#-}"
      j=0
      while ((j < ${#cl})); do
        c="${cl:j:1}"
        classify_short "$c"
        case "$kind" in
          flag) ;;
          pat|patfile|path|glob|val)
            rest="${cl:j+1}"
            if [[ -z "$rest" ]]; then
              ((i + 1 < n)) || return 1
              [[ "${tokredir[$((i + 1))]}" == 1 ]] && return 1
              i=$((i + 1))
              rest="${toks[$i]}"
            fi
            apply_value "$kind" "$rest"
            break
            ;;
          *) return 1 ;;
        esac
        j=$((j + 1))
      done
    fi
    i=$((i + 1))
  done
  # First operand is the pattern unless -e/--regexp/-f/--file supplied it (grep family, rg).
  i=0
  if ((T_POSPAT && !pat_set)); then
    i=1
  fi
  for ((; i < ${#pos[@]}; i++)); do
    check_str "${pos[$i]}"
  done
  return 0
}

full_segment() {
  local joined
  printf -v joined '%s\n' "${toks[@]}"
  check_str "$joined"
}

process_segment() {
  local n=${#toks[@]} i=0 cmd sub
  ((n == 0)) && return
  # Leading VAR=value tokens: the value is checked.
  while ((i < n)) && [[ "${tokredir[$i]}" == 0 && "${toks[$i]}" == [A-Za-z_]*=* && "${toks[$i]%%=*}" != *[!A-Za-z0-9_]* ]]; do
    check_str "${toks[$i]}"
    i=$((i + 1))
  done
  ((i >= n)) && return
  if [[ "${tokredir[$i]}" == 1 ]]; then
    full_segment
    return
  fi
  cmd="${toks[$i]}"
  case "$cmd" in
    grep|egrep|fgrep)
      load_tables grep
      parse_search $((i + 1)) || full_segment
      ;;
    rg)
      load_tables rg
      parse_search $((i + 1)) || full_segment
      ;;
    ast-grep|sg)
      if ((i + 1 >= n)); then
        return
      fi
      sub="${toks[$((i + 1))]}"
      if [[ "${tokredir[$((i + 1))]}" == 1 ]]; then
        full_segment
      elif [[ "$sub" == run ]]; then
        load_tables astrun
        parse_search $((i + 2)) || full_segment
      elif [[ "$sub" == scan ]]; then
        load_tables astscan
        parse_search $((i + 2)) || full_segment
      elif [[ "$sub" == -* ]]; then
        load_tables astrun
        parse_search $((i + 1)) || full_segment
      else
        full_segment
      fi
      ;;
    *)
      full_segment
      ;;
  esac
}

# Quote-aware segment split + tokenizer (no eval). Precondition: needs_full is false (quotes balanced).
scan_command() {
  local s="$1" i=0 n=${#1} c next state=none cur="" in_tok=0 cur_redir=0 redir_next=0
  toks=()
  tokredir=()
  while ((i < n)); do
    c="${s:i:1}"
    case "$state" in
      sq)
        if [[ "$c" == "'" ]]; then state=none; else cur+="$c"; fi
        ;;
      dq)
        if [[ "$c" == '"' ]]; then
          state=none
        elif [[ "$c" == '\' ]]; then
          next="${s:i+1:1}"
          if [[ "$next" == '"' || "$next" == '\' ]]; then
            cur+="$next"
            i=$((i + 1))
          else
            cur+="$c"
          fi
        else
          cur+="$c"
        fi
        ;;
      none)
        case "$c" in
          ' '|$'\t'|$'\r')
            end_token
            ;;
          $'\n'|';')
            end_token
            end_segment
            ;;
          '|')
            end_token
            end_segment
            next="${s:i+1:1}"
            [[ "$next" == '|' || "$next" == '&' ]] && i=$((i + 1))
            ;;
          '&')
            next="${s:i+1:1}"
            if [[ "$next" == '>' ]]; then
              # &> / &>> redirect
              end_token
              redir_next=1
              i=$((i + 1))
              [[ "${s:i+1:1}" == '>' ]] && i=$((i + 1))
            else
              end_token
              end_segment
              [[ "$next" == '&' ]] && i=$((i + 1))
            fi
            ;;
          '<'|'>')
            # a bare fd number before the operator (2>) is not an operand
            if ((in_tok)) && [[ "$cur" == [0-9]* && "$cur" != *[!0-9]* ]]; then
              in_tok=0
              cur=""
            fi
            end_token
            redir_next=1
            while [[ "${s:i+1:1}" == [\<\>\&\|] ]]; do i=$((i + 1)); done
            ;;
          *)
            # starts or continues a token (quotes and backslash included)
            if ((!in_tok)); then
              in_tok=1
              cur_redir=$redir_next
              redir_next=0
              cur=""
            fi
            if [[ "$c" == "'" ]]; then
              state=sq
            elif [[ "$c" == '"' ]]; then
              state=dq
            elif [[ "$c" == '\' ]]; then
              i=$((i + 1))
              cur+="${s:i:1}"
            else
              cur+="$c"
            fi
            ;;
        esac
        ;;
    esac
    i=$((i + 1))
  done
  end_token
  end_segment
}

end_token() {
  if ((in_tok)); then
    toks+=("$cur")
    tokredir+=("$cur_redir")
    in_tok=0
    cur=""
  fi
}

end_segment() {
  process_segment
  toks=()
  tokredir=()
  redir_next=0
}

if [[ "$tool" == Bash ]]; then
  command_line=$(printf '%s' "$input" | jq -r "$filter")
  if needs_full "$command_line"; then
    check_str "$command_line"
    # quotes/backslashes may split a name (.e"n"v, .e\nv): also check the text with them removed
    stripped="${command_line//[\"\'\\]/}"
    check_str "$stripped"
  else
    scan_command "$command_line"
  fi
  exit 0
fi

while IFS= read -r candidate; do
  [[ -z "$candidate" ]] && continue
  name=$(printf '%s' "${candidate##*/}" | tr '[:upper:]' '[:lower:]')
  is_protected && block_file "$candidate"
done < <(printf '%s' "$input" | jq -r "$filter")

# Grep glob / Glob pattern: wildcard values (.env*) are matched like search globs
if [[ -n "${glob_filter:-}" ]]; then
  while IFS= read -r candidate; do
    [[ -z "$candidate" ]] && continue
    check_glob "$candidate"
  done < <(printf '%s' "$input" | jq -r "$glob_filter")
fi
exit 0
