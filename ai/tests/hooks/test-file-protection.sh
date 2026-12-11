#!/usr/bin/env bash
# Table test for hooks/file-protection.sh.
# Usage: test-file-protection.sh [hook-path]   (default: config/claude/hooks/file-protection.sh)
# Each row feeds a tool call as JSON on stdin and compares the hook's exit code
# (allow = 0, block = 2). Prints "PASS|FAIL <n> <expected> <input>"; exits 1 on any FAIL.

if ! command -v jq >/dev/null 2>&1; then
  echo "test requires jq" >&2
  exit 1
fi

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../lib.sh"
hook="${1:-$REPO_ROOT/config/claude/hooks/file-protection.sh}"
fails=0

# check <n> <expected-exit> <label> <json>
check() {
  local n="$1" expected="$2" label="$3" json="$4" actual
  printf '%s' "$json" | bash "$hook" >/dev/null 2>&1
  actual=$?
  if [[ "$actual" == "$expected" ]]; then
    echo "PASS $n $expected $label"
  else
    echo "FAIL $n $expected (got $actual) $label"
    fails=$((fails + 1))
  fi
}

# bash_row <n> <expected-exit> <command>
bash_row() {
  check "$1" "$2" "$3" "$(jq -n --arg c "$3" '{tool_name:"Bash",tool_input:{command:$c}}')"
}

allow() { bash_row "$1" 0 "$2"; }
block() { bash_row "$1" 2 "$2"; }

allow 1 'grep process.env src/x.ts'
allow 2 'grep -rn "process.env" src'
allow 3 'rg process.env'
allow 4 "rg -n 'process.env.API_KEY' src"
allow 5 'grep -e process.env -e dotenv src/x.ts'
allow 6 'egrep "\.env" src/x.ts'
allow 7 "ast-grep run -p 'process.env.\$K' -l ts src"
allow 8 "ast-grep run -p 'process.env.API_KEY' -l ts src"
allow 9 'grep process.env src/x.ts | head -5'
allow 10 'grep -c process.env src/x.ts && echo done'
allow 11 'grep x .env.example'
allow 12 'cat README.md'
allow 41 'docker run img'

block 7a 'grep process.env.$HOME src'
block 13 'cat .env'
block 14 'grep KEY .env'
block 15 'rg KEY config/.env.local'
block 16 'grep -e process.env .env'
block 17 'grep -f .env src'
block 18 'grep KEY < .env'
block 19 'grep KEY <.env'
block 20 'grep -r KEY --include=.env .'
block 21 "rg KEY -g '.env*' ."
block 22 'grep "KEY" ".env"'
block 23 'grep process.env src/x.ts; cat .env'
block 24 'grep x src && cat .env'
block 25 'cat .env | grep KEY'
block 26 $'grep process.env src/x.ts\ncat .env'
block 27 "grep 'unterminated .env"
block 28 "grep 'unterminated process.env src"
block 29 'grep "$(echo .env)" x'
block 30 'env grep process.env src'
block 31 'bash -c "grep process.env src"'
block 32 'grep --weird-opt process.env src'
block 33 'ast-grep scan -r .env src'
block 34 'docker run --env-file .env img'
block 35 'docker run --env-file=.env img'
block 36 'docker run -v ./.env:/app/config img'
block 37 'docker run --mount type=bind,source=.env,target=/app/.env img'
block 38 'podman run --env-file .env img'
block 39 'docker compose --env-file .env up'
block 40 'docker run -e FOO=process.env img'
block 42a 'cat x.secrets'
block 42b 'cat req.http'
block 42c 'cat LocalDBConfig.kt'
block 43 'FOO=.env grep x src'

# Gate path (`$` present): quote/backslash-split names must still be caught
block G1 'cat .e"n"v $x'
block G2 'cat .e\nv $x'
block G3 "cat .e'n'v \$x"
block G4 'cat \.env $x'
allow G5 'echo hello $x'

# Non-Bash regression rows
check N1 2 'Read .env' '{"tool_name":"Read","tool_input":{"file_path":".env"}}'
check N2 0 'Read README.md' '{"tool_name":"Read","tool_input":{"file_path":"README.md"}}'
check N3 2 'Grep path=.env' '{"tool_name":"Grep","tool_input":{"pattern":"x","path":".env"}}'
check N4 2 'Glob pattern=**/.env' '{"tool_name":"Glob","tool_input":{"pattern":"**/.env"}}'
check N7 2 'Grep glob=.env*' '{"tool_name":"Grep","tool_input":{"pattern":"x","glob":".env*"}}'
check N8 2 'Grep glob=*.secrets' '{"tool_name":"Grep","tool_input":{"pattern":"x","glob":"**/*.secrets"}}'
check N9 0 'Grep glob=*.kt' '{"tool_name":"Grep","tool_input":{"pattern":"x","glob":"*.kt"}}'
check N10 2 'Glob pattern=.env*' '{"tool_name":"Glob","tool_input":{"pattern":".env*"}}'
check N11 2 'Glob pattern=**/*.http' '{"tool_name":"Glob","tool_input":{"pattern":"**/*.http"}}'
check N12 2 'NotebookEdit notebook_path=x/.env' '{"tool_name":"NotebookEdit","tool_input":{"notebook_path":"x/.env"}}'
check N13 0 'NotebookEdit notebook_path=x/nb.ipynb' '{"tool_name":"NotebookEdit","tool_input":{"notebook_path":"x/nb.ipynb"}}'
check N14 0 'NotebookEdit without path' '{"tool_name":"NotebookEdit","tool_input":{}}'
check N15 2 'MultiEdit file_path=x/.env' '{"tool_name":"MultiEdit","tool_input":{"file_path":"x/.env","edits":[]}}'
check N16 0 'MultiEdit file_path=x/main.kt' '{"tool_name":"MultiEdit","tool_input":{"file_path":"x/main.kt","edits":[]}}'
check N17 0 'MultiEdit without path' '{"tool_name":"MultiEdit","tool_input":{}}'
check N5 2 'malformed JSON' 'not json{'
check N6 2 'empty tool_name' '{"tool_name":"","tool_input":{}}'

# settings.json registers the hook for every tool the hook handles
matcher=$(jq -r '[.hooks.PreToolUse[]? | select(any(.hooks[]?; (.command // "") | test("file-protection"))) | .matcher] | first // ""' \
  "$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../../../config/claude" && pwd -P)/settings.json")
for tool in Read Edit Write Grep Glob Bash NotebookEdit MultiEdit; do
  [[ "|$matcher|" == *"|$tool|"* ]] || { echo "FAIL matcher lacks $tool (got '$matcher')"; fails=$((fails + 1)); }
done

if [[ "$fails" -gt 0 ]]; then
  echo "$fails row(s) FAILED" >&2
  exit 1
fi
echo "all rows passed"
