#!/usr/bin/env bash
# Tests for scripts/typescript-ls: TSGO_BIN override, symlink invocation, tsc symlink resolution, no readlink -f.
# Usage: test-typescript-ls.sh [script-path]   (default: scripts/typescript-ls)
# Runs in a mktemp sandbox; prints PASS|FAIL lines, exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../ai/tests/lib.sh"
script="${1:-$REPO_ROOT/scripts/typescript-ls}"
fails=0
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
mkdir -p "$sandbox/bin"

report() {
  local ok="$1" n="$2" label="$3"
  if [[ "$ok" == 1 ]]; then
    echo "PASS $n $label"
  else
    echo "FAIL $n $label"
    fails=$((fails + 1))
  fi
}

# 1: direct call with TSGO_BIN override.
out=$(TSGO_BIN=/bin/echo bash "$script" ignored-plugin-arg)
report "$([[ "$out" == "--lsp --stdio" ]] && echo 1 || echo 0)" 1 "TSGO_BIN=/bin/echo direct (got '$out')"

# 2: via symlink named typescript-language-server.
ln -s "$script" "$sandbox/bin/typescript-language-server"
out=$(TSGO_BIN=/bin/echo "$sandbox/bin/typescript-language-server" --stdio)
report "$([[ "$out" == "--lsp --stdio" ]] && echo 1 || echo 0)" 2 "TSGO_BIN=/bin/echo via symlink (got '$out')"

# 3: no readlink -f / realpath in the script.
if grep -Eq 'readlink -f|realpath' "$script"; then
  report 0 3 "script free of readlink -f/realpath"
else
  report 1 3 "script free of readlink -f/realpath"
fi

# 4: without TSGO_BIN, tsc found through a symlink resolves to the package dir (stub node prints its package arg).
pkg="$sandbox/pkg"
mkdir -p "$pkg/bin" "$sandbox/stubs"
printf '#!/bin/sh\n' >"$pkg/bin/tsc"
chmod +x "$pkg/bin/tsc"
ln -s "$pkg/bin/tsc" "$sandbox/stubs/tsc"
# Stub node prints the path of an echo-like executable, which the script then execs.
mkdir -p "$sandbox/pkgexe"
printf '#!/bin/sh\necho "exec:$*"\n' >"$sandbox/pkgexe/exe"
chmod +x "$sandbox/pkgexe/exe"
printf '#!/bin/sh\nprintf "%%s\\n" "%s/exe"\n' "$sandbox/pkgexe" >"$sandbox/stubs/node"
chmod +x "$sandbox/stubs/node"
out=$(PATH="$sandbox/stubs:$PATH" TSGO_BIN="" bash "$script" 2>&1)
report "$([[ "$out" == "exec:--lsp --stdio" ]] && echo 1 || echo 0)" 4 "tsc via symlink, node stub (got '$out')"

# 5: the package dir handed to node is the physical one (<pkg>, not the stubs dir).
printf '#!/bin/sh\nprintf "%%s\\n" "$3" >"%s/node-arg"\nprintf "%%s\\n" "%s/exe"\n' \
  "$sandbox" "$sandbox/pkgexe" >"$sandbox/stubs/node"
PATH="$sandbox/stubs:$PATH" TSGO_BIN="" bash "$script" >/dev/null 2>&1
want=$(cd -P "$pkg" && pwd -P)
got=$(cat "$sandbox/node-arg" 2>/dev/null)
report "$([[ "$got" == "$want" ]] && echo 1 || echo 0)" 5 "package dir passed to node (got '$got', want '$want')"

# 6: no TSGO_BIN and no tsc on PATH -> clear error, exit 1.
mkdir -p "$sandbox/empty"
err=$(PATH="$sandbox/empty" TSGO_BIN="" "$BASH" "$script" 2>&1 >/dev/null)
rc=$?
report "$([[ $rc -eq 1 && "$err" == *"tsc not found"* ]] && echo 1 || echo 0)" 6 "tsc missing -> clear error (rc=$rc, got '$err')"

[[ $fails -eq 0 ]] || { echo "$fails failure(s)"; exit 1; }
echo "all passed"
