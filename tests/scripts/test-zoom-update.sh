#!/usr/bin/env bash
# Test for scripts/zoom_update.sh (--check-only, Linux-only guard, stored-deb re-verification).
# Usage: test-zoom-update.sh   (run it under `bash` and `/bin/bash`)
# Every case runs in a sandbox HOME with shims first on PATH: uname (fake OS), curl (local fixture) and
# dpkg/apt/sudo/gpg that record any call and fail. No network, no sudo, no real install.
# Prints "PASS|FAIL <case>" plus one line per failed assertion; exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../ai/tests/lib.sh"
SCRIPT=$REPO_ROOT/scripts/zoom_update.sh

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/zoom-update-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
trap 'rm -rf "$TMP_ROOT"' EXIT

passes=0
fails=0
case_fails=0
OUT="" RC=0
H="$TMP_ROOT/home"
SHIM="$TMP_ROOT/shim"
CALLS="$TMP_ROOT/calls"
REAL_PATH="$PATH"

fail() {
  echo "  FAIL: $1"
  case_fails=$((case_fails + 1))
}

assert_rc() { # expected label
  [[ "$RC" == "$1" ]] || fail "$2: expected exit $1, got $RC; output: $OUT"
}

assert_has() { # needle label
  [[ "$OUT" == *"$1"* ]] || fail "$2: output lacks '$1'; output: $OUT"
}

assert_no_calls() { # label
  [[ ! -s "$CALLS" ]] || fail "$1: forbidden command called: $(cat "$CALLS")"
}

# begin_case <fake-os> [remote-version]: fresh sandbox, shims for uname/curl and forbidden tools
begin_case() {
  local os="$1" ver="${2:-6.1.2.3}" tool
  case_fails=0
  rm -rf "$H" "$SHIM" "$CALLS" "$TMP_ROOT/curl.urls"
  mkdir -p "$H" "$SHIM"
  printf '#!/bin/sh\nif [ "$1" = "-s" ]; then echo "%s"; else /usr/bin/uname "$@"; fi\n' "$os" >"$SHIM/uname"
  # curl: HEAD request (-I) reports the redirect target carrying the version; anything else is a failure
  cat >"$SHIM/curl" <<EOF
#!/bin/sh
case "\$*" in
  *-sIL*) echo "\$*" >> "$TMP_ROOT/curl.urls"; printf 'https://cdn.zoom.us/prod/${ver}/zoom_amd64.deb' ;;
  *) echo "curl download attempted: \$*" >> "$CALLS"; exit 22 ;;
esac
EOF
  for tool in dpkg dpkg-query apt sudo gpg; do
    printf '#!/bin/sh\necho "%s $*" >> "%s"\nexit 99\n' "$tool" "$CALLS" >"$SHIM/$tool"
  done
  chmod +x "$SHIM"/*
}

end_case() { # name
  if [[ $case_fails -eq 0 ]]; then
    echo "PASS $1"
    passes=$((passes + 1))
  else
    echo "FAIL $1"
    fails=$((fails + 1))
  fi
}

# run_zoom [args...]: runs the script under the interpreter running this test
run_zoom() {
  OUT=$(env HOME="$H" PATH="$SHIM:$REAL_PATH" "${TEST_BASH:-bash}" "$SCRIPT" "$@" 2>&1)
  RC=$?
}

# ---- cases ----

begin_case Linux
bash -n "$SCRIPT" 2>&1
RC=$?
OUT="bash -n"
assert_rc 0 "syntax"
end_case "bash -n"

if command -v shellcheck >/dev/null 2>&1; then
  begin_case Linux
  OUT=$(shellcheck "$SCRIPT" 2>&1)
  RC=$?
  assert_rc 0 "shellcheck"
  end_case "shellcheck"
fi

for os in Linux; do
  begin_case "$os" 6.1.2.3
  run_zoom --check-only
  assert_rc 0 "$os check-only"
  assert_has "6.1.2.3" "$os check-only prints version"
  assert_no_calls "$os check-only"
  [[ ! -e "$H/.local/share/zoom_update" ]] || fail "$os check-only created the update dir"
  end_case "--check-only on $os"
done

begin_case Linux 6.9.9.9
OUT=$(env HOME="$H" PATH="$SHIM:$REAL_PATH" ZOOM_VERSION_URL="file://$TMP_ROOT/none" \
  bash "$SCRIPT" --check-only 2>&1)
RC=$?
assert_rc 0 "ZOOM_VERSION_URL override"
grep -q "file://$TMP_ROOT/none" "$TMP_ROOT/curl.urls" 2>/dev/null || fail "curl was not asked for ZOOM_VERSION_URL"
assert_has "6.9.9.9" "ZOOM_VERSION_URL override prints version"
end_case "ZOOM_VERSION_URL is honored"

# Non-Linux: refuse before any network, sudo or dpkg use, with and without --check-only
for os in Darwin FreeBSD; do
  for args in "" "--check-only"; do
    begin_case "$os"
    # shellcheck disable=SC2086
    run_zoom $args
    assert_rc 1 "$os ${args:-install}"
    assert_has "Linux (deb-based) only" "$os ${args:-install} message"
    assert_no_calls "$os ${args:-install}"
    [[ ! -e "$TMP_ROOT/curl.urls" ]] || fail "$os ${args:-install}: curl was used: $(cat "$TMP_ROOT/curl.urls")"
    end_case "$os ${args:-install} exits 1 before any network call"
  done
done

# Linux stored-deb reuse: a user-writable .fpr marker must not skip signature verification before sudo
# linux_stored_case <gpg-verify-result: good|bad>: stored 6.1.2.3 deb + marker, installed 1.0, remote 6.1.2.3
linux_stored_case() {
  begin_case Linux 6.1.2.3
  mkdir -p "$H/.local/share/zoom_update"
  echo tampered >"$H/.local/share/zoom_update/zoom_6.1.2.3_amd64.deb"
  echo FAKEFPR >"$H/.local/share/zoom_update/zoom_6.1.2.3_amd64.deb.fpr"
  cat >"$SHIM/curl" <<'SHIM_CURL'
#!/bin/sh
out=""
prev=""
for a in "$@"; do
  [ "$prev" = "-o" ] && out="$a"
  prev="$a"
done
case "$*" in
  *-sIL*) printf 'https://cdn.zoom.us/prod/6.1.2.3/zoom_amd64.deb' ;;
  *) echo "curl $*" >> "$CALLS_FILE"; printf -- '-----BEGIN PGP PUBLIC KEY BLOCK-----\n' > "$out" ;;
esac
SHIM_CURL
  cat >"$SHIM/dpkg" <<'SHIM_DPKG'
#!/bin/sh
if [ "$1" = "--compare-versions" ]; then [ "$2" = "1.0" ] && exit 1; exit 0; fi
echo "dpkg $*" >> "$CALLS_FILE"
SHIM_DPKG
  printf '#!/bin/sh\necho "install ok installed|1.0"\n' >"$SHIM/dpkg-query"
  printf '#!/bin/sh\necho "sudo $*" >> "$CALLS_FILE"\n' >"$SHIM/sudo"
  cat >"$SHIM/gpg" <<'SHIM_GPG'
#!/bin/sh
case "$*" in
  *--verify*)
    echo "gpg --verify $*" >> "$CALLS_FILE"
    if [ "$GPG_VERIFY" = good ]; then
      echo "[GNUPG:] GOODSIG AAAA Zoom"
      echo "[GNUPG:] VALIDSIG 84C365D6CC9A4886CA926BCC4F2197399706AC24 x x x x x x x x 84C365D6CC9A4886CA926BCC4F2197399706AC24"
      exit 0
    fi
    echo "[GNUPG:] BADSIG AAAA Zoom"; exit 1 ;;
  *--with-colons*) echo "pub:u:::::::"; echo "fpr:::::::::84C365D6CC9A4886CA926BCC4F2197399706AC24:" ;;
  *) exit 0 ;;
esac
SHIM_GPG
  chmod +x "$SHIM"/*
  OUT=$(env HOME="$H" PATH="$SHIM:$REAL_PATH" CALLS_FILE="$CALLS" GPG_VERIFY="$1" bash "$SCRIPT" 2>&1)
  RC=$?
}

linux_stored_case bad
assert_rc 1 "linux stored deb with bad signature"
grep -q '^gpg --verify' "$CALLS" 2>/dev/null || fail "stored deb was not verified before sudo"
! grep -Eq '^(sudo|dpkg -i)' "$CALLS" 2>/dev/null || fail "sudo/dpkg ran for an unverified stored deb: $(cat "$CALLS")"
end_case "Linux re-verifies a stored deb and refuses a bad signature"

linux_stored_case good
assert_rc 0 "linux stored deb with good signature"
grep -q '^sudo dpkg -i -E -G .*zoom_6.1.2.3_amd64.deb' "$CALLS" 2>/dev/null || fail "verified stored deb was not installed: $(cat "$CALLS")"
end_case "Linux installs a stored deb after re-verification"

begin_case Linux
grep -n 'sort -V' "$SCRIPT" | while IFS=: read -r line _; do echo "$line"; done >"$TMP_ROOT/sortv.lines"
linux_start=$(grep -n '^# BEGIN linux' "$SCRIPT" | cut -d: -f1)
linux_end=$(grep -n '^# END linux' "$SCRIPT" | cut -d: -f1)
if [[ -z "$linux_start" || -z "$linux_end" ]]; then
  fail "linux section markers not found"
else
  while read -r line; do
    if [[ "$line" -lt "$linux_start" || "$line" -gt "$linux_end" ]]; then
      fail "sort -V outside the linux section at line $line"
    fi
  done <"$TMP_ROOT/sortv.lines"
fi
end_case "sort -V only inside the Linux branch"

echo "$passes passed, $fails failed"
[[ $fails -eq 0 ]]
