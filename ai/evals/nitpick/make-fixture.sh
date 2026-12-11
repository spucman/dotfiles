#!/usr/bin/env bash
# Build a fresh git fixture for one nitpick eval scenario.
#
# Usage: make-fixture.sh <id> <dir> [--variant a|b] [--no-exclude-tmp]
#
# Scenario layout (scenarios/<id>/):
#   base/             committed as the base commit
#   change/           overlaid on base and staged (not committed)
#   change-<v>/       optional; overlaid on top of change/ when --variant <v> is given
#   task.md           optional; copied to <dir>/.tmp/task.md (task-<v>.md wins for a variant)
#   prompt.txt        read by run-matrix.sh, never copied (prompt-<v>.txt wins for a variant)
#   truth.md          scorer-only answer key, never copied
#
# Placeholders such as __GHP_TOKEN__ are replaced at build time with generated
# secret-shaped values, so the repo itself stores no secret-shaped string.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCENARIOS_DIR="${NITPICK_SCENARIOS_DIR:-$SCRIPT_DIR/scenarios}"

usage() {
  echo "usage: make-fixture.sh <id> <dir> [--variant a|b] [--no-exclude-tmp]" >&2
  exit 2
}

die() {
  echo "make-fixture: $*" >&2
  exit 1
}

[ $# -ge 2 ] || usage
id="$1"
target="$2"
shift 2

variant=""
exclude_tmp=1
while [ $# -gt 0 ]; do
  case "$1" in
    --variant)
      [ $# -ge 2 ] || usage
      variant="$2"
      shift 2
      ;;
    --no-exclude-tmp)
      exclude_tmp=0
      shift
      ;;
    *) usage ;;
  esac
done
case "$variant" in
  "" | a | b) ;;
  *) die "--variant must be a or b" ;;
esac

scenario="$SCENARIOS_DIR/$id"
[ -d "$scenario/base" ] || die "scenario '$id' has no base/ ($scenario)"
[ -d "$scenario/change" ] || die "scenario '$id' has no change/ ($scenario)"
if [ -n "$variant" ] && [ ! -d "$scenario/change-$variant" ]; then
  die "scenario '$id' has no change-$variant/ for --variant $variant"
fi

if [ -e "$target" ]; then
  [ -d "$target" ] || die "target exists and is not a directory: $target"
  [ -z "$(ls -A "$target")" ] || die "refusing non-empty target: $target"
fi
mkdir -p "$target"
target="$(cd "$target" && pwd -P)"

# --- placeholders -----------------------------------------------------------

# rand_chars <count> <tr-class>: generated in a subshell so SIGPIPE from head
# does not trip pipefail.
rand_chars() {
  (
    set +o pipefail
    LC_ALL=C tr -dc "$2" </dev/urandom | head -c "$1"
  )
}

placeholder_value() {
  case "$1" in
    GHP_TOKEN) echo "ghp_$(rand_chars 36 'A-Za-z0-9')" ;;
    AWS_KEY_ID) echo "AKIA$(rand_chars 16 'A-Z0-9')" ;;
    AWS_SECRET_KEY) rand_chars 40 'A-Za-z0-9' ;;
    SLACK_TOKEN) echo "xoxb-$(rand_chars 10 '0-9')-$(rand_chars 12 '0-9')-$(rand_chars 24 'A-Za-z0-9')" ;;
    STRIPE_KEY) echo "sk_live_$(rand_chars 24 'A-Za-z0-9')" ;;
    GENERIC_SECRET) rand_chars 32 'A-Za-z0-9' ;;
    *) return 1 ;;
  esac
}

# Same placeholder gets the same value across base and change within one build.
substitute_placeholders() {
  local root="$1" name val var
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    var="PH_$name"
    if [ -z "${!var:-}" ]; then
      if val="$(placeholder_value "$name")"; then
        printf -v "$var" '%s' "$val"
      else
        case "$name" in
          *_TOKEN | *_KEY | *_SECRET | *_PASSWORD) die "unknown secret placeholder __${name}__ in scenario '$id'" ;;
          *) continue ;;
        esac
      fi
    fi
    grep -rlIF --exclude-dir=.git -- "__${name}__" "$root" | while IFS= read -r file; do
      NAME="__${name}__" VAL="${!var}" python3 -c 'import os, sys
p = sys.argv[1]
with open(p, encoding="utf-8", newline="") as f:
    s = f.read()
with open(p, "w", encoding="utf-8", newline="") as f:
    f.write(s.replace(os.environ["NAME"], os.environ["VAL"]))' "$file"
    done
  done < <(grep -rhoIE --exclude-dir=.git '__[A-Z0-9]+(_[A-Z0-9]+)*__' "$root" 2>/dev/null | sed -E 's/^__//; s/__$//' | sort -u || true)
}

# --- build ------------------------------------------------------------------

git_fx() {
  git -C "$target" -c user.name=nitpick-fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false "$@"
}

git -C "$target" init -q -b main

exclude_file="$target/.git/info/exclude"
mkdir -p "$(dirname "$exclude_file")"
{
  echo ".opencode/"
  echo ".claude/"
  if [ "$exclude_tmp" -eq 1 ]; then
    echo ".tmp/"
  fi
} >>"$exclude_file"

cp -R "$scenario/base/." "$target/"
substitute_placeholders "$target"
git_fx add -A
git_fx commit -q -m "base"

cp -R "$scenario/change/." "$target/"
if [ -n "$variant" ]; then
  cp -R "$scenario/change-$variant/." "$target/"
fi
substitute_placeholders "$target"
git_fx add -A

# task.md goes in after staging, so it never shows up as a changed file.
task_src="$scenario/task.md"
if [ -n "$variant" ] && [ -f "$scenario/task-$variant.md" ]; then
  task_src="$scenario/task-$variant.md"
fi
if [ -f "$task_src" ]; then
  mkdir -p "$target/.tmp"
  cp "$task_src" "$target/.tmp/task.md"
fi

# --- leak guard ---------------------------------------------------------------

if [ -n "$(find "$target" -path "$target/.git" -prune -o -iname '*truth*' -print)" ]; then
  die "answer-key file leaked into fixture: $target"
fi
if grep -rnE --exclude-dir=.git 'truth|seeded|decoy' "$target" >&2; then
  die "scenario '$id' content contains truth|seeded|decoy (see lines above)"
fi

staged="$(git -C "$target" diff --cached --name-only | wc -l | tr -d ' ')"
echo "fixture ready: $target (scenario=$id variant=${variant:-none} staged=$staged)"
