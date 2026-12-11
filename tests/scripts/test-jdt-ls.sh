#!/usr/bin/env bash
# Tests for scripts/jdt-ls: -configuration dir per OS/arch, missing-dir error, invocation via symlink.
# Usage: test-jdt-ls.sh [script-path]   (default: scripts/jdt-ls)
# Runs in a mktemp sandbox (HOME, JDTLS_HOME, PATH shims); prints PASS|FAIL lines, exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../ai/tests/lib.sh"
script="${1:-$REPO_ROOT/scripts/jdt-ls}"
real_uname=$(command -v uname)
fails=0
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT

export HOME="$sandbox/home"
export JDTLS_HOME="$sandbox/jdtls"
export JDTLS_WORKSPACE="$sandbox/cache"
export JDTLS_JAVA_HOME="$sandbox/jdk"
export CLAUDE_SESSION_ID="test-session"
mkdir -p "$HOME" "$JDTLS_HOME/plugins" "$JDTLS_JAVA_HOME/bin" "$sandbox/shim" "$sandbox/bin"
touch "$JDTLS_HOME/plugins/org.eclipse.equinox.launcher_x.jar"

make_config_dirs() {
  local d
  for d in config_mac_arm config_mac config_linux config_linux_arm; do
    mkdir -p "$JDTLS_HOME/$d"
  done
}
make_config_dirs

# Stub java: one argument per line.
printf '#!/bin/sh\nfor a in "$@"; do printf "%%s\\n" "$a"; done\n' >"$JDTLS_JAVA_HOME/bin/java"
chmod +x "$JDTLS_JAVA_HOME/bin/java"

# Shim uname: -s/-m come from FAKE_OS/FAKE_ARCH when set, everything else is the real uname.
cat >"$sandbox/shim/uname" <<SHIM
#!/bin/sh
case "\$1" in
  -s) [ -n "\${FAKE_OS:-}" ] && { echo "\$FAKE_OS"; exit 0; } ;;
  -m) [ -n "\${FAKE_ARCH:-}" ] && { echo "\$FAKE_ARCH"; exit 0; } ;;
esac
exec "$real_uname" "\$@"
SHIM
chmod +x "$sandbox/shim/uname"
ln -s "$script" "$sandbox/bin/jdtls"

report() {
  local ok="$1" n="$2" label="$3"
  if [[ "$ok" == 1 ]]; then
    echo "PASS $n $label"
  else
    echo "FAIL $n $label"
    fails=$((fails + 1))
  fi
}

# config_arg <cmd...>: prints the argument after -configuration from the stub java output.
config_arg() {
  "$@" 2>/dev/null </dev/null | awk 'prev == "-configuration" { print; exit } { prev = $0 }'
}

# row <n> <os> <arch> <expected-dir>
row() {
  local n="$1" os="$2" arch="$3" expected="$4" got
  got=$(FAKE_OS="$os" FAKE_ARCH="$arch" PATH="$sandbox/shim:$PATH" config_arg bash "$script")
  report "$([[ "$got" == "$JDTLS_HOME/$expected" ]] && echo 1 || echo 0)" "$n" "$os-$arch -> $expected (got '$got')"
}

row 1 Darwin arm64 config_mac_arm
row 2 Darwin x86_64 config_mac
row 3 Linux x86_64 config_linux
row 4 Linux aarch64 config_linux_arm

# Current platform without shim.
case "$("$real_uname" -s)-$("$real_uname" -m)" in
  Darwin-arm64) cur=config_mac_arm ;;
  Darwin-x86_64) cur=config_mac ;;
  Linux-x86_64) cur=config_linux ;;
  Linux-aarch64) cur=config_linux_arm ;;
  *) cur="" ;;
esac
if [[ -n "$cur" ]]; then
  got=$(config_arg bash "$script")
  report "$([[ "$got" == "$JDTLS_HOME/$cur" ]] && echo 1 || echo 0)" 5 "current platform -> $cur (got '$got')"
fi

# Missing config dir: exit 1, stderr names the dir and JDTLS_HOME.
rmdir "$JDTLS_HOME/config_linux"
err=$(FAKE_OS=Linux FAKE_ARCH=x86_64 PATH="$sandbox/shim:$PATH" bash "$script" 2>&1 >/dev/null </dev/null)
rc=$?
ok=0
[[ $rc -eq 1 && "$err" == *"$JDTLS_HOME/config_linux"* ]] && ok=1
report "$ok" 6 "missing config dir -> exit 1 naming dir (rc=$rc)"
make_config_dirs

# Unsupported platform: exit 1.
FAKE_OS=Plan9 FAKE_ARCH=mips PATH="$sandbox/shim:$PATH" bash "$script" >/dev/null 2>&1 </dev/null
rc=$?
report "$([[ $rc -eq 1 ]] && echo 1 || echo 0)" 7 "unsupported platform -> exit 1 (rc=$rc)"

# Invoked through a symlink named jdtls.
got=$(FAKE_OS=Darwin FAKE_ARCH=arm64 PATH="$sandbox/shim:$PATH" config_arg "$sandbox/bin/jdtls")
report "$([[ "$got" == "$JDTLS_HOME/config_mac_arm" ]] && echo 1 || echo 0)" 8 "via symlink jdtls (got '$got')"

# 9: .sdkmanrc java value that is not a plain version (path traversal) is rejected, never executed.
proj="$sandbox/proj"
mkdir -p "$proj" "$HOME/.sdkman/evil/bin" "$HOME/.sdkman/candidates/java" "$sandbox/pj"
printf '#!/bin/sh\necho EVIL-JAVA\n' >"$HOME/.sdkman/evil/bin/java"
printf '#!/bin/sh\necho PATH-JAVA\n' >"$sandbox/pj/java"
chmod +x "$HOME/.sdkman/evil/bin/java" "$sandbox/pj/java"
printf 'java=../../evil\n' >"$proj/.sdkmanrc"
out=$(env -u JDTLS_JAVA_HOME -u JAVA_HOME JDTLS_PROJECT_DIR="$proj" PATH="$sandbox/pj:$PATH" bash "$script" 2>&1 </dev/null)
ok=0
[[ "$out" != *EVIL-JAVA* && "$out" == *"invalid"* && "$out" == *PATH-JAVA* ]] && ok=1
report "$ok" 9 "traversal in .sdkmanrc java= rejected, falls back to PATH java (got '$out')"

# 10: unsafe CLAUDE_SESSION_ID is refused before it can reach rm -rf.
mkdir -p "$JDTLS_WORKSPACE/victim"
touch "$JDTLS_WORKSPACE/victim/keep"
err=$(CLAUDE_SESSION_ID='../victim' bash "$script" 2>&1 >/dev/null </dev/null)
rc=$?
ok=0
[[ $rc -ne 0 && "$err" == *CLAUDE_SESSION_ID* && -f "$JDTLS_WORKSPACE/victim/keep" ]] && ok=1
report "$ok" 10 "unsafe CLAUDE_SESSION_ID refused, victim dir intact (rc=$rc)"

# 11: no java anywhere -> friendly error, exit 1.
mkdir -p "$sandbox/nojava"
for t in sed head xargs dirname find uname basename mkdir rm kill cat; do
  ln -sf "$(command -v "$t")" "$sandbox/nojava/$t"
done
err=$(env -u JDTLS_JAVA_HOME -u JAVA_HOME JDTLS_PROJECT_DIR="$sandbox/empty-proj" PATH="$sandbox/nojava" "$BASH" "$script" 2>&1 >/dev/null </dev/null)
rc=$?
report "$([[ $rc -eq 1 && "$err" == *"java not found"* ]] && echo 1 || echo 0)" 11 "missing java -> friendly error (rc=$rc, got '$err')"

# 12: missing plugins dir -> friendly error naming JDTLS_HOME.
err=$(JDTLS_HOME="$sandbox/no-such-jdtls" bash "$script" 2>&1 >/dev/null </dev/null)
rc=$?
report "$([[ $rc -eq 1 && "$err" == *"launcher JAR was not found"* ]] && echo 1 || echo 0)" 12 "missing plugins dir -> friendly error (rc=$rc, got '$err')"

[[ $fails -eq 0 ]] || { echo "$fails failure(s)"; exit 1; }
echo "all passed"
