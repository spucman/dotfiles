#!/usr/bin/env bash
# Table test for ai/lib/jsonc.sh (jsonc_strip: comments and trailing commas removed, strings untouched).
# Usage: test-jsonc.sh   (run it under `bash` and `/bin/bash`)
# Prints "PASS|FAIL <case>"; exits 1 on any FAIL. Needs jq.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../lib.sh"
LIB_DIR=$AI_DIR/lib

if ! command -v jq >/dev/null 2>&1; then
  echo "test requires jq" >&2
  exit 1
fi

# shellcheck source=../../../lib/jsonc.sh
source "$LIB_DIR/jsonc.sh"

fails=0

# check <label> <jsonc-input> <expected compact json>
check() {
  local got
  got=$(printf '%s\n' "$2" | jsonc_strip | jq -c . 2>&1)
  if [[ "$got" == "$3" ]]; then
    echo "PASS $1"
  else
    echo "FAIL $1: expected '$3', got '$got'"
    fails=$((fails + 1))
  fi
}

check "plain json unchanged" '{"a": 1}' '{"a":1}'
check "line comment" $'{"a": 1, // note\n"b": 2}' '{"a":1,"b":2}'
check "block comment single line" '{"a": /* x */ 1}' '{"a":1}'
check "block comment multi line" $'{"a": 1, /* one\ntwo */ "b": 2}' '{"a":1,"b":2}'
check "url in string kept" '{"u": "https://example.com/x"}' '{"u":"https://example.com/x"}'
check "comment marker in string kept" '{"u": "a // b /* c */"}' '{"u":"a // b /* c */"}'
check "escaped quote in string" '{"u": "say \"hi\" // not a comment"}' '{"u":"say \"hi\" // not a comment"}'
check "trailing comma in object" $'{"a": 1,\n}' '{"a":1}'
check "trailing comma in array" '{"a": [1, 2,]}' '{"a":[1,2]}'
check "trailing comma before comment then brace" $'{"a": 1, // c\n}' '{"a":1}'
check "comma inside string before brace kept" '{"a": ",}"}' '{"a":",}"}'
check "inner comma kept" '{"a": [1, 2], "b": 3}' '{"a":[1,2],"b":3}'

[[ $fails -eq 0 ]]
