#!/usr/bin/env bash
# Test for scripts/claude-usage: token source order, error messages, CLAUDE_USAGE_URL allowlist, refused redirects
# and proxies, single-line failures (timeout, truncated or non-JSON body, wrong types), rendering of the usage windows
# and extra_usage, and the cache (key per account/URL, TTL, stale fallback for transient failures only, back-off,
# 0700/0600, unsafe dir).
# Usage: test-claude-usage.sh   (run it under `bash` and `/bin/bash`)
# Every case runs in a sandbox HOME with a stub `security` first on PATH; no network, real ~ and Keychain untouched.
# Prints "PASS|FAIL <case>" plus one line per failed assertion; exits 1 on any FAIL.

source "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../../ai/tests/lib.sh"
SCRIPT=$REPO_ROOT/scripts/claude-usage

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/claude-usage-test.XXXXXX") || exit 1
TMP_ROOT=$(cd -P "$TMP_ROOT" && pwd -P)
# EXIT also covers abort by signal (the INT/TERM traps turn it into an exit): the stub server must not outlive the run
trap '[[ -n "${HTTP_PID:-}" ]] && kill "$HTTP_PID" 2>/dev/null; rm -rf "$TMP_ROOT"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# No test may write into the repo tree (no __pycache__)
export PYTHONDONTWRITEBYTECODE=1

# Env the script reads or that could route around the sandbox, unset in every run so nothing leaks in from the host
# (an explicit VAR=value after it wins)
CLEAN_UNSET=(-u CLAUDE_OAUTH_TOKEN -u CLAUDE_USAGE_URL -u CLAUDE_KEYCHAIN_SERVICE -u CLAUDE_KEYCHAIN_TIMEOUT
  -u CLAUDE_CONFIG_DIR -u CLAUDE_USAGE_CACHE_TTL -u XDG_CACHE_HOME -u http_proxy -u HTTP_PROXY -u https_proxy
  -u HTTPS_PROXY -u all_proxy -u ALL_PROXY -u no_proxy -u NO_PROXY)

passes=0
fails=0
case_fails=0
OUT="" ERR="" RC=0
H="$TMP_ROOT/home"
STUB_BIN="$TMP_ROOT/bin"
CACHE="$TMP_ROOT/cache"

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

# begin_case: fresh sandbox HOME, stub security that fails and records its call
begin_case() {
  case_fails=0
  rm -rf "$H" "$STUB_BIN" "$CACHE"
  mkdir -p "$H/.claude" "$STUB_BIN"
  printf '#!/bin/sh\necho "stub security called" >> "%s/security.calls"\nexit 44\n' "$TMP_ROOT" >"$STUB_BIN/security"
  chmod +x "$STUB_BIN/security"
  rm -f "$TMP_ROOT/security.calls"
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

# usage_cmd [VAR=value...]: runs the script with a clean token env and the cache off; extra vars override
usage_cmd() {
  env "${CLEAN_UNSET[@]}" CLAUDE_KEYCHAIN_TIMEOUT=60 CLAUDE_USAGE_CACHE_TTL=0 USER=testuser HOME="$H" \
    PATH="$STUB_BIN:$PATH" "$@" python3 "$SCRIPT"
}

# run_usage: stdout and stderr merged into OUT; run_usage_split: stderr in ERR
run_usage() {
  OUT=$(usage_cmd "$@" 2>&1)
  RC=$?
}

run_usage_split() {
  OUT=$(usage_cmd "$@" 2>"$TMP_ROOT/stderr")
  RC=$?
  ERR=$(cat "$TMP_ROOT/stderr")
}

write_fixture() { # file json
  printf '%s\n' "$2" >"$1"
}

# ---- cases ----

# py_mod_eval <python-expr> [VAR=value...]: loads the script as a module in a sandbox env and prints the expression
py_mod_eval() {
  local expr="$1"
  shift
  OUT=$(env "${CLEAN_UNSET[@]}" USER=testuser HOME="$H" "$@" python3 - "$SCRIPT" "$expr" <<'PY' 2>&1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("claude_usage", sys.argv[1])
spec = importlib.util.spec_from_loader("claude_usage", loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)
print(eval(sys.argv[2], {"mod": mod, "sys": sys}))
PY
)
  RC=$?
}

begin_case
OUT=$(python3 -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' "$SCRIPT" 2>&1)
RC=$?
assert_rc 0 "compile in memory"
end_case "script compiles (in memory, nothing written)"

begin_case
run_usage
assert_rc 1 "no source"
assert_has "CLAUDE_OAUTH_TOKEN" "no source names env"
assert_has ".credentials.json" "no source names file"
assert_has "keychain" "no source names keychain"
end_case "error names all three sources"

begin_case
write_fixture "$TMP_ROOT/usage.json" '{"five_hour":{"utilization":42.0},"seven_day":{"utilization":10.0}}'
write_fixture "$H/.claude/.credentials.json" '{"claudeAiOauth":{"accessToken":"file-token"}}'
run_usage CLAUDE_USAGE_URL="file://$TMP_ROOT/usage.json"
assert_rc 0 "file token"
assert_has "5h: 42%" "file token prints 5h"
assert_has "7d: 10%" "file token prints 7d"
end_case "credentials file + USAGE_URL override"

begin_case
write_fixture "$TMP_ROOT/usage.json" '{"five_hour":{"utilization":50.0}}'
run_usage CLAUDE_OAUTH_TOKEN=env-token CLAUDE_USAGE_URL="file://$TMP_ROOT/usage.json"
assert_rc 0 "env token only"
assert_has "5h: 50%" "env token prints usage"
end_case "env token without file"

begin_case
write_fixture "$H/.claude/.credentials.json" '{"claudeAiOauth":{"accessToken":"file-token"}}'
OUT=$(env "${CLEAN_UNSET[@]}" HOME="$H" CLAUDE_OAUTH_TOKEN=env-token python3 - "$SCRIPT" <<'PY' 2>&1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("claude_usage", sys.argv[1])
spec = importlib.util.spec_from_loader("claude_usage", loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)
print(mod.load_token())
PY
)
RC=$?
assert_rc 0 "precedence"
[[ "$OUT" == "env-token" ]] || fail "env token must win over file: got '$OUT'"
end_case "env token wins over file"

begin_case
mkdir -p "$TMP_ROOT/cfg"
write_fixture "$TMP_ROOT/cfg/.credentials.json" '{"claudeAiOauth":{"accessToken":"cfg-token"}}'
write_fixture "$H/.claude/.credentials.json" '{"claudeAiOauth":{"accessToken":"home-token"}}'
py_mod_eval 'mod.token_from_file()[0]' CLAUDE_CONFIG_DIR="$TMP_ROOT/cfg"
assert_rc 0 "config dir credentials"
[[ "$OUT" == "cfg-token" ]] || fail "CLAUDE_CONFIG_DIR credentials must win over ~/.claude: got '$OUT'"
py_mod_eval 'mod.token_from_file()[0]' CLAUDE_CONFIG_DIR=
[[ "$OUT" == "home-token" ]] || fail "empty CLAUDE_CONFIG_DIR falls back to ~/.claude: got '$OUT'"
rm "$TMP_ROOT/cfg/.credentials.json"
py_mod_eval 'mod.token_from_file()[1]' CLAUDE_CONFIG_DIR="$TMP_ROOT/cfg"
assert_has "$TMP_ROOT/cfg/.credentials.json: not found" "error names the config dir file"
end_case "credentials file: CLAUDE_CONFIG_DIR overrides ~/.claude"

begin_case
write_fixture "$H/.claude/.credentials.json" 'not json'
run_usage
assert_rc 1 "corrupt file"
assert_has "CLAUDE_OAUTH_TOKEN" "corrupt file still names all sources"
end_case "corrupt credentials file falls through"

for url in "file:///x/usage.json" "http://127.0.0.1:8080/u" "http://localhost/u" "https://localhost:9/u" "http://[::1]:80/u"; do
  begin_case
  py_mod_eval 'mod.usage_url()' CLAUDE_USAGE_URL="$url"
  assert_rc 0 "override $url"
  [[ "$OUT" == "$url" ]] || fail "local override '$url' not honored: '$OUT'"
  end_case "CLAUDE_USAGE_URL accepts $url"
done

for url in "https://evil.example.com/usage" "http://169.254.169.254/x" "http://localhost.evil.com/u" \
  "ftp://127.0.0.1/u" 'http://evil.com\@127.0.0.1/' "http://127.0.0.1@evil.com/" "http://127.0.0.1:80@evil.com/" \
  "file://evil.com/x"; do
  begin_case
  write_fixture "$H/.claude/.credentials.json" '{"claudeAiOauth":{"accessToken":"file-token"}}'
  run_usage CLAUDE_USAGE_URL="$url"
  assert_rc 1 "remote override $url"
  assert_has "CLAUDE_USAGE_URL" "refusal names the variable"
  end_case "CLAUDE_USAGE_URL refuses $url"
done

begin_case
py_mod_eval 'mod.usage_url()'
assert_rc 0 "default url"
[[ "$OUT" == "https://api.anthropic.com/api/oauth/usage" ]] || fail "default endpoint wrong: '$OUT'"
end_case "default endpoint without override"

# Keychain timeout: env-configurable, TimeoutExpired is reported as a source failure (any OS, subprocess is patched)
begin_case
OUT=$(env "${CLEAN_UNSET[@]}" HOME="$H" CLAUDE_KEYCHAIN_TIMEOUT=7 python3 - "$SCRIPT" <<'PY' 2>&1
import importlib.machinery, importlib.util, subprocess, sys
loader = importlib.machinery.SourceFileLoader("claude_usage", sys.argv[1])
spec = importlib.util.spec_from_loader("claude_usage", loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)
seen = {}
def fake_run(cmd, **kw):
    seen["timeout"] = kw.get("timeout")
    raise subprocess.TimeoutExpired(cmd, kw.get("timeout"))
mod.subprocess.run = fake_run
sys.platform = "darwin"
print(mod.token_from_keychain(), seen["timeout"])
PY
)
RC=$?
assert_rc 0 "keychain timeout"
assert_has "TimeoutExpired" "timeout is reported"
assert_has "7" "CLAUDE_KEYCHAIN_TIMEOUT is passed to subprocess"
end_case "keychain TimeoutExpired is a clean source failure and the timeout is configurable"

# ---- keychain lookup (any OS: sys.platform is patched to darwin, `security` is a recording shim on PATH) ----

# sha8 <string>: first 8 hex chars of sha256, computed with the system tool (not the script's own code)
sha8() {
  local sum
  if command -v sha256sum >/dev/null 2>&1; then
    sum=$(printf '%s' "$1" | sha256sum)
  else
    sum=$(printf '%s' "$1" | shasum -a 256)
  fi
  printf '%s' "${sum:0:8}"
}

# kc_shim <exit> <stdout>: shim records one argv entry per line and prints the canned stdout
kc_shim() {
  printf '%s' "$2" >"$TMP_ROOT/security.out"
  printf '#!/bin/sh\nfor a in "$@"; do printf "%%s\\n" "$a"; done > "%s/security.argv"\ncat "%s/security.out"\nexit %s\n' \
    "$TMP_ROOT" "$TMP_ROOT" "$1" >"$STUB_BIN/security"
  chmod +x "$STUB_BIN/security"
  rm -f "$TMP_ROOT/security.argv"
}

# kc_load <fn> [VAR=value...]: runs mod.<fn>() as on macOS; prints the return value, or the exit message on SystemExit
kc_load() {
  local fn="$1"
  shift
  OUT=$(env "${CLEAN_UNSET[@]}" -u USER -u LOGNAME \
    CLAUDE_KEYCHAIN_TIMEOUT=60 HOME="$H" PATH="$STUB_BIN:$PATH" "$@" python3 - "$SCRIPT" "$fn" <<'PY' 2>&1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("claude_usage", sys.argv[1])
spec = importlib.util.spec_from_loader("claude_usage", loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)
sys.platform = "darwin"
try:
    print(getattr(mod, sys.argv[2])())
except SystemExit as e:
    print(e.code)
PY
  )
  RC=$?
}

assert_argv() { # expected-argv-joined-by-| label
  local got
  got=$(tr '\n' '|' <"$TMP_ROOT/security.argv" 2>/dev/null)
  [[ "$got" == "$1|" ]] || fail "$2: security argv '$got', expected '$1|'"
}

KC_JSON='{"claudeAiOauth":{"accessToken":"kc-token"}}'

begin_case
kc_shim 0 "$KC_JSON"
kc_load token_from_keychain USER=testuser
assert_rc 0 "default service"
assert_argv "find-generic-password|-s|Claude Code-credentials|-a|testuser|-w" "default service and account"
assert_has "kc-token" "default service returns token"
end_case "keychain lookup: default service and -a \$USER"

begin_case
kc_shim 0 "$KC_JSON"
kc_load token_from_keychain LOGNAME=loguser
assert_rc 0 "account fallback"
assert_argv "find-generic-password|-s|Claude Code-credentials|-a|loguser|-w" "account falls back to getpass.getuser()"
end_case "keychain lookup: account falls back to getpass.getuser() without USER"

begin_case
kc_shim 0 "$KC_JSON"
kc_load token_from_keychain USER=testuser CLAUDE_CONFIG_DIR=/x/y
assert_rc 0 "config dir"
assert_argv "find-generic-password|-s|Claude Code-credentials-$(sha8 /x/y)|-a|testuser|-w" "CLAUDE_CONFIG_DIR suffix"
end_case "keychain lookup: CLAUDE_CONFIG_DIR adds -<sha256[:8]> suffix"

begin_case
kc_shim 0 "$KC_JSON"
kc_load token_from_keychain USER=testuser CLAUDE_CONFIG_DIR="/x/y/"
assert_argv "find-generic-password|-s|Claude Code-credentials-$(sha8 /x/y/)|-a|testuser|-w" "no normalisation"
end_case "keychain lookup: CLAUDE_CONFIG_DIR is hashed exactly as set (trailing slash kept)"

begin_case
kc_shim 0 "$KC_JSON"
kc_load token_from_keychain USER=testuser CLAUDE_CONFIG_DIR=
assert_argv "find-generic-password|-s|Claude Code-credentials|-a|testuser|-w" "empty config dir"
end_case "keychain lookup: empty CLAUDE_CONFIG_DIR adds no suffix"

begin_case
kc_shim 0 "$KC_JSON"
kc_load token_from_keychain USER=testuser CLAUDE_CONFIG_DIR=/x/y CLAUDE_KEYCHAIN_SERVICE=My-Service
assert_argv "find-generic-password|-s|My-Service|-a|testuser|-w" "override wins"
end_case "keychain lookup: CLAUDE_KEYCHAIN_SERVICE wins over CLAUDE_CONFIG_DIR"

begin_case
kc_shim 0 '{"claudeAiOauth":{"accessToken":""}}'
kc_load load_token USER=testuser
assert_rc 0 "empty accessToken"
assert_has "No OAuth token found" "empty accessToken is no token"
assert_has "CLAUDE_OAUTH_TOKEN" "empty accessToken error names env"
assert_has ".credentials.json" "empty accessToken error names file"
assert_has "keychain" "empty accessToken error names keychain"
assert_has "empty accessToken" "empty accessToken error says why"
end_case "keychain lookup: empty accessToken falls through, error names all sources"

begin_case
kc_shim 0 '{"claudeAiOauth":{}}'
kc_load token_from_keychain USER=testuser
assert_has "without claudeAiOauth.accessToken" "missing accessToken"
end_case "keychain lookup: JSON without accessToken is no token"

begin_case
kc_shim 0 'plain-token'
kc_load token_from_keychain USER=testuser
assert_has "plain-token" "non-JSON output"
end_case "keychain lookup: non-JSON output is used as a plain token"

begin_case
write_fixture "$H/.claude/.credentials.json" '{"claudeAiOauth":{"accessToken":""}}'
kc_shim 44 ''
kc_load load_token USER=testuser
assert_has "No OAuth token found" "empty file token"
assert_has "empty accessToken" "empty file token is named"
end_case "credentials file: empty accessToken falls through with a reason"

# ---- loopback http stub: redirects are refused, bad bodies exit with one line ----

# start_http: serves /ok, /redir (302 to /second), /code/<n> (status n), /longreason (503 with a 1000-char reason),
# /uml (429 with a non-ASCII reason), /notjson, /array, /truncated, /badtypes, /badutil, /nan, /ansi and anything
# else as {} on a free loopback port; logs "<path>|<Authorization>|<User-Agent>" per request to $HTTP_LOG; sets
# HTTP_PID and HTTP_BASE
start_http() {
  HTTP_LOG="$TMP_ROOT/http.log"
  rm -f "$HTTP_LOG" "$TMP_ROOT/http.port"
  : >"$HTTP_LOG"
  cat >"$TMP_ROOT/http-stub.py" <<'PY'
import http.server, sys

log_path, port_path = sys.argv[1], sys.argv[2]
BODIES = {
    "/notjson": b"<html>nope</html>",
    "/array": b"[1, 2]",
    "/ok": b'{"five_hour":{"utilization":50.0}}',
    "/badtypes": b'{"extra_usage":{"is_enabled":true,"used_credits":"5","monthly_limit":1000}}',
    "/badutil": b'{"five_hour":{"utilization":"x"}}',
    "/nan": b'{"five_hour":{"utilization":NaN}}',
    "/ansi": b'{"extra_usage":{"is_enabled":true,"used_credits":100,"monthly_limit":1000,"currency":"\\u001b[31mEUR"}}',
}

# status and reason phrase for paths that need a specific one (\u00dc: a non-ASCII reason, latin-1 on the wire)
REASONS = {"/longreason": (503, "R" * 1000), "/uml": (429, "Zu viele Anfragen - \u00dcberlast")}

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        with open(log_path, "a") as f:
            f.write(f"{self.path}|{self.headers.get('Authorization', '-')}|{self.headers.get('User-Agent', '-')}\n")
        if self.path == "/redir":
            self.send_response(302)
            self.send_header("Location", f"http://127.0.0.1:{self.server.server_port}/second")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        body = BODIES.get(self.path, b"{}")
        status = int(self.path.rsplit("/", 1)[1]) if self.path.startswith("/code/") else 200
        status, reason = REASONS.get(self.path, (status, None))
        self.send_response(status, reason)
        # /truncated promises more bytes than it sends, then closes: the client sees IncompleteRead
        self.send_header("Content-Length", "100" if self.path == "/truncated" else str(len(body)))
        self.end_headers()
        self.wfile.write(b'{"five_hour"' if self.path == "/truncated" else body)

    def log_message(self, *args):
        pass

server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
with open(port_path, "w") as f:
    f.write(str(server.server_port))
server.serve_forever()
PY
  python3 "$TMP_ROOT/http-stub.py" "$HTTP_LOG" "$TMP_ROOT/http.port" &
  HTTP_PID=$!
  local i
  for i in $(seq 1 50); do
    [[ -s "$TMP_ROOT/http.port" ]] && break
    sleep 0.1
  done
  HTTP_BASE="http://127.0.0.1:$(cat "$TMP_ROOT/http.port")"
}

stop_http() {
  kill "$HTTP_PID" 2>/dev/null
  wait "$HTTP_PID" 2>/dev/null
  HTTP_PID=""
}

http_requests() { # number of requests the stub has seen
  wc -l <"$HTTP_LOG" | tr -d ' '
}

assert_err_has() { # needle label
  [[ "$ERR" == *"$1"* ]] || fail "$2: stderr lacks '$1'; stderr: $ERR"
}

assert_no_traceback() { # label
  [[ "$OUT$ERR" != *Traceback* ]] || fail "$1: traceback; output: $OUT$ERR"
}

begin_case
start_http
run_usage CLAUDE_OAUTH_TOKEN=secret-token CLAUDE_USAGE_URL="$HTTP_BASE/ok"
stop_http
assert_rc 0 "http ok"
assert_has "5h: 50%" "http ok prints usage"
grep -q '^/ok|Bearer secret-token|' "$HTTP_LOG" || fail "http ok: Authorization header missing: $(cat "$HTTP_LOG")"
if grep -qi 'claude-code' "$HTTP_LOG"; then fail "http ok: User-Agent spoofs Claude Code: $(cat "$HTTP_LOG")"; fi
grep -q '^/ok|Bearer secret-token|-$' "$HTTP_LOG" || fail "http ok: expected no User-Agent at all: $(cat "$HTTP_LOG")"
end_case "loopback http: 200 response is read, no User-Agent header at all"

begin_case
start_http
run_usage CLAUDE_OAUTH_TOKEN=secret-token CLAUDE_USAGE_URL="$HTTP_BASE/ok" http_proxy=http://127.0.0.1:9 \
  HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 no_proxy= NO_PROXY=
stop_http
assert_rc 0 "proxy env"
assert_has "5h: 50%" "proxy env is ignored"
end_case "loopback http: proxy environment is never used"

begin_case
start_http
run_usage CLAUDE_OAUTH_TOKEN=secret-token CLAUDE_USAGE_URL="$HTTP_BASE/redir"
stop_http
assert_rc 1 "redirect"
assert_has "API error 302" "redirect surfaces as an API error"
[[ "$OUT" != *Traceback* ]] || fail "redirect: traceback; output: $OUT"
grep -q '^/redir|Bearer secret-token|' "$HTTP_LOG" ||
  fail "redirect: first request lacked the token: $(cat "$HTTP_LOG")"
if grep -q '^/second' "$HTTP_LOG"; then fail "redirect followed, token forwarded: $(cat "$HTTP_LOG")"; fi
end_case "loopback http: redirect is refused, token not forwarded"

begin_case
start_http
run_usage CLAUDE_OAUTH_TOKEN=secret-token CLAUDE_USAGE_URL="$HTTP_BASE/notjson"
stop_http
assert_rc 1 "not json"
assert_has "Invalid response: not JSON" "not json message"
[[ "$OUT" != *Traceback* ]] || fail "not json: traceback; output: $OUT"
[[ $(printf '%s\n' "$OUT" | wc -l) -eq 1 ]] || fail "not json: expected one line; output: $OUT"
end_case "loopback http: non-JSON body exits with one line"

begin_case
start_http
run_usage CLAUDE_OAUTH_TOKEN=secret-token CLAUDE_USAGE_URL="$HTTP_BASE/array"
stop_http
assert_rc 1 "json array"
assert_has "Invalid response: expected a JSON object" "json array message"
[[ "$OUT" != *Traceback* ]] || fail "json array: traceback; output: $OUT"
[[ $(printf '%s\n' "$OUT" | wc -l) -eq 1 ]] || fail "json array: expected one line; output: $OUT"
end_case "loopback http: JSON array body exits with one line"

begin_case
start_http
run_usage CLAUDE_OAUTH_TOKEN=t CLAUDE_USAGE_URL="$HTTP_BASE/truncated"
stop_http
assert_rc 1 "truncated body"
assert_has "Network error: IncompleteRead" "truncated body message"
assert_no_traceback "truncated body"
[[ $(printf '%s\n' "$OUT" | wc -l) -eq 1 ]] || fail "truncated body: expected one line; output: $OUT"
end_case "loopback http: truncated body (http.client.HTTPException) exits with one line"

# Timeouts cannot be provoked portably from bash: patch the opener and the response read
begin_case
OUT=$(env "${CLEAN_UNSET[@]}" HOME="$H" python3 - "$SCRIPT" <<'PY' 2>&1
import importlib.machinery, importlib.util, socket, sys, urllib.request
loader = importlib.machinery.SourceFileLoader("claude_usage", sys.argv[1])
spec = importlib.util.spec_from_loader("claude_usage", loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)

def connect_timeout(self, *args, **kwargs):
    raise socket.timeout("timed out")

class StalledResponse:
    def __enter__(self):
        return self
    def __exit__(self, *exc):
        return False
    def read(self):
        raise socket.timeout("timed out")

for opener in (connect_timeout, lambda self, *a, **kw: StalledResponse()):
    urllib.request.OpenerDirector.open = opener
    try:
        mod.fetch_usage("t")
    except mod.FetchError as e:
        print(f"{e}|{e.transient}")
PY
)
RC=$?
assert_rc 0 "timeout"
[[ "$OUT" == $'Network error: timed out|True\nNetwork error: timed out|True' ]] ||
  fail "timeouts are transient FetchErrors: got '$OUT'"
end_case "timeout (connect and read) is a one-line transient FetchError"

# ---- rendering: utilization is a 0-100 percentage; null / disabled extra_usage ----

# run_fixture <json> [VAR=value...]: runs the script against a file:// fixture with an env token
run_fixture() {
  local json="$1"
  shift
  write_fixture "$TMP_ROOT/usage.json" "$json"
  run_usage CLAUDE_OAUTH_TOKEN=t CLAUDE_USAGE_URL="file://$TMP_ROOT/usage.json" "$@"
}

begin_case
run_fixture '{"five_hour":{"utilization":42.0},"seven_day":{"utilization":30.975}}'
assert_rc 0 "percent scale"
[[ "$OUT" == "5h: 42%  7d: 31%" ]] || fail "utilization is already a percentage: got '$OUT'"
end_case "utilization 0-100 is printed as is (rounded)"

begin_case
run_fixture '{"five_hour":{"utilization":null},"seven_day":{}}'
assert_rc 0 "null utilization"
[[ "$OUT" == "5h: 0%  7d: 0%" ]] || fail "null utilization counts as 0: got '$OUT'"
end_case "null utilization does not crash"

begin_case
run_fixture '{"five_hour":null,"seven_day":null,
  "extra_usage":{"is_enabled":true,"monthly_limit":10000,"used_credits":2550,"currency":"USD"}}'
assert_rc 0 "enterprise"
[[ "$OUT" == '$25.50/$100' ]] || fail "enterprise shape prints the extra line: got '$OUT'"
end_case "enterprise shape: null windows, extra_usage populated"

begin_case
run_fixture '{"five_hour":{"utilization":42.0},
  "extra_usage":{"is_enabled":false,"monthly_limit":null,"used_credits":null}}'
assert_rc 0 "extra disabled"
[[ "$OUT" == "5h: 42%" ]] || fail "disabled extra_usage falls through to windows: got '$OUT'"
end_case "extra_usage disabled: windows are shown"

begin_case
run_fixture '{"extra_usage":{"is_enabled":false,"monthly_limit":null,"used_credits":null}}'
assert_rc 0 "extra disabled, no windows"
[[ "$OUT" == "No usage data available" ]] || fail "disabled extra_usage and no windows: got '$OUT'"
end_case "extra_usage disabled, no windows: no usage data"

begin_case
run_fixture '{"extra_usage":{"is_enabled":true,"monthly_limit":null,"used_credits":null,"currency":null}}'
assert_rc 0 "extra null fields"
[[ "$OUT" == '$0.00/$0' ]] || fail "null extra fields count as 0 / USD: got '$OUT'"
end_case "extra_usage with null fields does not crash"

begin_case
run_fixture '{"five_hour":{"utilization":42.0},
  "extra_usage":{"used_credits":500,"monthly_limit":5000,"currency":"EUR"}}'
assert_rc 0 "extra without is_enabled"
[[ "$OUT" == "EUR 5.00/EUR 50" ]] || fail "extra without is_enabled and a limit prints the extra line: got '$OUT'"
end_case "extra_usage without is_enabled and monthly_limit > 0 is used"

for body in '{"five_hour":{"utilization":true}}' '{"five_hour":"x"}' '{"extra_usage":[1]}' \
  '{"extra_usage":{"is_enabled":true,"used_credits":[]}}' '{"five_hour":{"utilization":1e999}}'; do
  begin_case
  run_fixture "$body"
  assert_rc 1 "unexpected types $body"
  assert_has "Invalid response: unexpected field types" "unexpected types $body"
  assert_no_traceback "unexpected types $body"
  end_case "unexpected field types are an invalid response: $body"
done

# ---- cache: ${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage/usage-<id>.json ----

# set_age <file> <seconds>: backdates the mtime
set_age() {
  python3 -c 'import os, sys, time; t = time.time() - float(sys.argv[2]); os.utime(sys.argv[1], (t, t))' "$1" "$2"
}

# mode_of <path>: octal permission bits
mode_of() {
  python3 -c 'import os, sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$1"
}

# cache_files: the cache files below $CACHE (empty when none)
cache_files() {
  ls "$CACHE"/claude-usage/usage-*.json 2>/dev/null
}

# cache_env <url> [token]: sets ENVV to the cache-relevant env of a run (pass "${ENVV[@]}" to seed_cache and run_usage)
cache_env() {
  ENVV=(XDG_CACHE_HOME="$CACHE" CLAUDE_USAGE_CACHE_TTL=300 CLAUDE_USAGE_URL="$1")
  [[ -n "${2:-}" ]] && ENVV+=(CLAUDE_OAUTH_TOKEN="$2")
  return 0
}

# locate_cache [VAR=value...]: sets CACHE_FILE and FAIL_FILE to the paths a run with the same vars will use
locate_cache() {
  py_mod_eval 'mod.cache_file()' "$@"
  CACHE_FILE="$OUT"
  FAIL_FILE="${CACHE_FILE%.json}.fail"
}

# seed_cache <json> <age-seconds> [VAR=value...]: writes the cache file the run with the same vars will look for
# (a negative age dates it in the future)
seed_cache() {
  local json="$1" age="$2"
  shift 2
  locate_cache "$@"
  mkdir -p "$(dirname "$CACHE_FILE")"
  chmod 700 "$(dirname "$CACHE_FILE")"
  printf '%s\n' "$json" >"$CACHE_FILE"
  chmod 600 "$CACHE_FILE"
  set_age "$CACHE_FILE" "$age"
}

GOOD='{"five_hour":{"utilization":12.0}}'

begin_case
cache_env "http://127.0.0.1:9/u"
seed_cache "$GOOD" 10 "${ENVV[@]}"
run_usage "${ENVV[@]}"
assert_rc 0 "fresh cache"
[[ "$OUT" == "5h: 12%" ]] || fail "fresh cache is served without token or request: got '$OUT'"
end_case "cache: fresh file is served without a token or request"

for code in 429 500 503; do
  begin_case
  start_http
  cache_env "$HTTP_BASE/code/$code" t
  seed_cache "$GOOD" 1000 "${ENVV[@]}"
  run_usage_split "${ENVV[@]}"
  stop_http
  assert_rc 0 "stale + $code"
  [[ "$OUT" == "5h: 12% ?" ]] || fail "stale cache on HTTP $code gets the ' ?' marker: got '$OUT'"
  assert_err_has "claude-usage: stale data (API error $code" "stale + $code reason"
  end_case "cache: stale file is used with ' ?' and a stderr reason on HTTP $code"
done

for path in code/401 code/403 code/404 redir; do
  begin_case
  start_http
  cache_env "$HTTP_BASE/$path" t
  seed_cache "$GOOD" 1000 "${ENVV[@]}"
  run_usage_split "${ENVV[@]}"
  stop_http
  assert_rc 1 "no stale for $path"
  [[ -z "$OUT" ]] || fail "$path must not print stale data: got '$OUT'"
  assert_err_has "API error" "$path reason on stderr"
  [[ "$ERR" != *"stale data"* ]] || fail "$path is not transient: $ERR"
  end_case "cache: $path is not transient, no stale fallback, reason on stderr"
done

begin_case
start_http
cache_env "$HTTP_BASE/code/429" t
seed_cache "$GOOD" 90000 "${ENVV[@]}"
run_usage_split "${ENVV[@]}"
stop_http
assert_rc 1 "older than 24h"
assert_err_has "API error 429" "older than 24h"
[[ -z "$OUT" ]] || fail "a cache older than 24h is never served stale: got '$OUT'"
end_case "cache: file older than 24h is never served stale"

begin_case
start_http
cache_env "$HTTP_BASE/truncated" t
seed_cache "$GOOD" 1000 "${ENVV[@]}"
run_usage_split "${ENVV[@]}"
stop_http
assert_rc 0 "stale + truncated"
[[ "$OUT" == "5h: 12% ?" ]] || fail "stale cache on a truncated body: got '$OUT'"
assert_err_has "Network error: IncompleteRead" "truncated reason"
assert_no_traceback "stale + truncated"
end_case "cache: truncated body falls back to the stale file"

begin_case
start_http
stop_http
cache_env "$HTTP_BASE/ok" t
seed_cache "$GOOD" 1000 "${ENVV[@]}"
run_usage "${ENVV[@]}"
assert_rc 0 "stale + network error"
assert_has "5h: 12% ?" "stale cache on a network error gets the ' ?' marker"
end_case "cache: stale file is used with ' ?' on a network error"

begin_case
cache_env "http://127.0.0.1:9/u"
seed_cache "$GOOD" 1000 "${ENVV[@]}"
run_usage "${ENVV[@]}"
assert_rc 1 "stale + no token"
assert_has "No OAuth token found" "stale cache does not hide a missing token"
end_case "cache: stale file does not apply to a missing token"

begin_case
start_http
cache_env "$HTTP_BASE/ok" secret-token
run_usage "${ENVV[@]}"
stop_http
assert_rc 0 "cache write"
CACHE_FILE=$(cache_files)
[[ -n "$CACHE_FILE" ]] || fail "successful fetch must write a cache file"
if [[ -n "$CACHE_FILE" ]]; then
  [[ "$(mode_of "$CACHE_FILE")" == 0o600 ]] || fail "cache file mode: $(mode_of "$CACHE_FILE")"
  [[ "$(mode_of "$CACHE/claude-usage")" == 0o700 ]] || fail "cache dir mode: $(mode_of "$CACHE/claude-usage")"
  if grep -q 'secret-token' "$CACHE_FILE"; then fail "the token must not be cached"; fi
fi
if find "$CACHE" -type f -exec grep -l 'secret-token' {} + 2>/dev/null | grep -q .; then
  fail "no file under the cache dir may contain the token"
fi
run_usage "${ENVV[@]}"
assert_rc 0 "second run from cache"
[[ "$OUT" == "5h: 50%" ]] || fail "second run is served from the cache without a server: got '$OUT'"
end_case "cache: written 0600 in a 0700 dir, response only, reused while fresh"

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
seed_cache "$GOOD" 10 "${ENVV[@]}"
ENVV+=(CLAUDE_USAGE_CACHE_TTL=0)
run_usage "${ENVV[@]}"
assert_rc 0 "ttl 0 reads live"
[[ "$OUT" == "5h: 50%" ]] || fail "TTL=0 ignores a fresh cache file: got '$OUT'"
rm -rf "$CACHE"
run_usage "${ENVV[@]}"
assert_rc 0 "ttl 0 live"
[[ ! -e "$CACHE" ]] || fail "TTL=0 must not write a cache: $(ls -R "$CACHE")"
cache_env "$HTTP_BASE/code/429" t
ENVV+=(CLAUDE_USAGE_CACHE_TTL=0)
run_usage "${ENVV[@]}"
stop_http
assert_rc 1 "ttl 0 failure"
[[ ! -e "$CACHE" ]] || fail "TTL=0 must not write a failure marker: $(ls -R "$CACHE")"
end_case "cache: TTL=0 neither reads nor writes (cache or failure marker)"

# A non-finite or invalid TTL means the default 300 s: a 1000 s old cache must NOT be served as fresh (live fetch)
for ttl in inf nan 1e999 abc ""; do
  begin_case
  start_http
  cache_env "$HTTP_BASE/ok" t
  seed_cache "$GOOD" 1000 "${ENVV[@]}"
  run_usage "${ENVV[@]}" CLAUDE_USAGE_CACHE_TTL="$ttl"
  stop_http
  assert_rc 0 "ttl '$ttl'"
  [[ "$OUT" == "5h: 50%" ]] || fail "TTL '$ttl' falls back to 300, so the old cache is stale: got '$OUT'"
  [[ "$(http_requests)" == 1 ]] || fail "TTL '$ttl': expected one live request: $(cat "$HTTP_LOG")"
  grep -q '50.0' "$CACHE_FILE" || fail "TTL '$ttl': the cache is refreshed: $(cat "$CACHE_FILE")"
  end_case "cache: TTL '$ttl' falls back to the default"
done

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
run_usage "${ENVV[@]}" CLAUDE_USAGE_CACHE_TTL=-5
stop_http
assert_rc 0 "negative ttl"
[[ ! -e "$CACHE" ]] || fail "a negative TTL disables the cache: $(ls -R "$CACHE")"
end_case "cache: negative TTL disables the cache"

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
seed_cache 'not json' 10 "${ENVV[@]}"
run_usage "${ENVV[@]}"
assert_rc 0 "corrupt cache"
[[ "$OUT" == "5h: 50%" ]] || fail "corrupt cache is ignored: got '$OUT'"
seed_cache '{"five_hour":{"utilization":"x"}}' 10 "${ENVV[@]}"
run_usage "${ENVV[@]}"
stop_http
[[ "$OUT" == "5h: 50%" ]] || fail "an unrenderable cache is ignored like a corrupt one: got '$OUT'"
end_case "cache: corrupt or unrenderable file is ignored"

begin_case
start_http
stop_http
cache_env "$HTTP_BASE/ok" t
seed_cache 'not json' 1000 "${ENVV[@]}"
run_usage "${ENVV[@]}"
assert_rc 1 "corrupt stale cache"
assert_has "Network error" "corrupt cache is no fallback"
end_case "cache: corrupt file is no stale fallback"

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
run_usage "${ENVV[@]}" CLAUDE_CONFIG_DIR="$TMP_ROOT/cfgA"
run_usage "${ENVV[@]}" CLAUDE_CONFIG_DIR="$TMP_ROOT/cfgB"
assert_rc 0 "second account"
[[ "$(http_requests)" == 2 ]] || fail "B must not see A's cache and makes its own request: $(cat "$HTTP_LOG")"
run_usage "${ENVV[@]}" CLAUDE_CONFIG_DIR="$TMP_ROOT/cfgA"
stop_http
[[ "$(http_requests)" == 2 ]] || fail "A is served from its own cache: $(cat "$HTTP_LOG")"
[[ "$(cache_files | wc -l | tr -d ' ')" == 2 ]] || fail "one cache file per CLAUDE_CONFIG_DIR: $(cache_files)"
end_case "cache: keyed per CLAUDE_CONFIG_DIR"

begin_case
start_http
cache_env "$HTTP_BASE/ok" token-one
run_usage "${ENVV[@]}"
cache_env "$HTTP_BASE/ok" token-two
run_usage "${ENVV[@]}"
stop_http
[[ "$(http_requests)" == 2 ]] || fail "another env token must not share a cache: $(cat "$HTTP_LOG")"
end_case "cache: keyed per env token (hash only, nothing stored)"

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
run_usage "${ENVV[@]}"
cache_env "$HTTP_BASE/other" t
run_usage "${ENVV[@]}"
stop_http
[[ "$(http_requests)" == 2 ]] || fail "another CLAUDE_USAGE_URL must not share a cache: $(cat "$HTTP_LOG")"
end_case "cache: keyed per CLAUDE_USAGE_URL"

# back-off: a recent transient failure with a usable stale cache means no new request
begin_case
start_http
cache_env "$HTTP_BASE/code/429" t
seed_cache "$GOOD" 1000 "${ENVV[@]}"
run_usage_split "${ENVV[@]}"
assert_rc 0 "first failure"
[[ -f "$FAIL_FILE" ]] || fail "a transient failure leaves a marker"
[[ -f "$FAIL_FILE" && "$(mode_of "$FAIL_FILE")" == 0o600 ]] || fail "marker mode: $(mode_of "$FAIL_FILE")"
run_usage_split "${ENVV[@]}"
stop_http
assert_rc 0 "back-off"
[[ "$OUT" == "5h: 12% ?" ]] || fail "back-off serves the stale cache with ' ?': got '$OUT'"
[[ "$(http_requests)" == 1 ]] || fail "the second run must not request: $(cat "$HTTP_LOG")"
end_case "cache: back-off after a transient failure"

# back-off without a usable stale cache (none, corrupt, older than 24 h): the last error is repeated, no request
for variant in none corrupt old; do
  begin_case
  start_http
  cache_env "$HTTP_BASE/code/429" t
  case $variant in
    none) locate_cache "${ENVV[@]}" ;;
    corrupt) seed_cache 'not json' 1000 "${ENVV[@]}" ;;
    old) seed_cache "$GOOD" 90000 "${ENVV[@]}" ;;
  esac
  run_usage_split "${ENVV[@]}"
  assert_rc 1 "first failure ($variant)"
  assert_err_has "API error 429: Too Many Requests" "first failure ($variant)"
  [[ -f "$FAIL_FILE" ]] || fail "$variant: a transient failure leaves a marker"
  [[ -f "$FAIL_FILE" && "$(mode_of "$FAIL_FILE")" == 0o600 ]] || fail "$variant: marker mode: $(mode_of "$FAIL_FILE")"
  run_usage_split "${ENVV[@]}"
  stop_http
  assert_rc 1 "back-off ($variant)"
  [[ "$ERR" == "API error 429: Too Many Requests (backing off)" ]] || fail "$variant: back-off message: '$ERR'"
  [[ -z "$OUT" ]] || fail "$variant: nothing on stdout: '$OUT'"
  [[ "$(http_requests)" == 1 ]] || fail "$variant: the second run must not request: $(cat "$HTTP_LOG")"
  end_case "cache: back-off without a usable stale cache ($variant)"
done

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
locate_cache "${ENVV[@]}"
mkdir -p "$(dirname "$FAIL_FILE")"
chmod 700 "$(dirname "$FAIL_FILE")"
: >"$FAIL_FILE"
run_usage_split "${ENVV[@]}"
stop_http
assert_rc 1 "marker without text"
[[ "$ERR" == "API error (backing off)" ]] || fail "a marker without text gives the generic message: '$ERR'"
[[ "$(http_requests)" == 0 ]] || fail "no request while backing off: $(cat "$HTTP_LOG")"
end_case "cache: back-off with an empty marker"

begin_case
start_http
cache_env "$HTTP_BASE/code/401" t
locate_cache "${ENVV[@]}"
run_usage_split "${ENVV[@]}"
assert_rc 1 "401"
[[ ! -e "$FAIL_FILE" ]] || fail "a non-transient error must not leave a marker"
run_usage_split "${ENVV[@]}"
stop_http
assert_err_has "API error 401" "401 again"
[[ "$(http_requests)" == 2 ]] || fail "the next run requests again: $(cat "$HTTP_LOG")"
end_case "cache: non-transient errors leave no marker"

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
seed_cache "$GOOD" 1000 "${ENVV[@]}"
touch "$FAIL_FILE"
set_age "$FAIL_FILE" -120
run_usage "${ENVV[@]}"
stop_http
[[ "$OUT" == "5h: 50%" ]] || fail "a marker dated in the future is ignored: got '$OUT'"
[[ "$(http_requests)" == 1 ]] || fail "expected a live request: $(cat "$HTTP_LOG")"
end_case "cache: failure marker with a future mtime is ignored"

begin_case
cache_env "http://127.0.0.1:9/u"
seed_cache "$GOOD" 1000 "${ENVV[@]}"
touch "$FAIL_FILE"
run_usage "${ENVV[@]}"
assert_rc 1 "back-off without token"
assert_has "No OAuth token found" "back-off does not hide a missing token"
end_case "cache: back-off with a stale file still needs a token"

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
seed_cache "$GOOD" 1000 "${ENVV[@]}"
touch "$FAIL_FILE"
set_age "$FAIL_FILE" 120
run_usage "${ENVV[@]}"
stop_http
assert_rc 0 "old marker"
[[ "$OUT" == "5h: 50%" ]] || fail "a marker older than 60s does not block the request: got '$OUT'"
[[ ! -e "$FAIL_FILE" ]] || fail "a successful fetch removes the marker"
end_case "cache: success removes the failure marker, old markers do not back off"

begin_case
start_http
cache_env "$HTTP_BASE/ok" t
seed_cache "$GOOD" 1000 "${ENVV[@]}"
touch "$FAIL_FILE"
set_age "$FAIL_FILE" 30
run_usage "${ENVV[@]}" CLAUDE_USAGE_CACHE_TTL=10
stop_http
[[ "$(http_requests)" == 1 ]] || fail "a 30s old marker is outside min(60, TTL=10): $(cat "$HTTP_LOG")"
end_case "cache: back-off window is capped by the TTL"

# responses that parse but cannot be rendered are invalid, never cached, never overwrite a good cache
for path in badtypes badutil nan; do
  begin_case
  start_http
  cache_env "$HTTP_BASE/$path" t
  seed_cache "$GOOD" 1000 "${ENVV[@]}"
  run_usage_split "${ENVV[@]}"
  assert_rc 0 "$path with cache"
  [[ "$OUT" == "5h: 12% ?" ]] || fail "$path falls back to the stale cache: got '$OUT'"
  assert_err_has "Invalid response: unexpected field types" "$path reason"
  assert_no_traceback "$path"
  grep -q '12.0' "$CACHE_FILE" || fail "$path must not overwrite a good cache: $(cat "$CACHE_FILE")"
  rm -rf "$CACHE"
  run_usage_split "${ENVV[@]}"
  stop_http
  assert_rc 1 "$path without cache"
  assert_err_has "Invalid response: unexpected field types" "$path message"
  assert_no_traceback "$path without cache"
  [[ -z "$(cache_files)" ]] || fail "$path must not be cached: $(cache_files)"
  end_case "cache: $path response is invalid, not cached, good cache kept"
done

begin_case
start_http
cache_env "$HTTP_BASE/empty" t
run_usage "${ENVV[@]}"
stop_http
assert_rc 0 "empty usage"
[[ "$OUT" == "No usage data available" ]] || fail "well-typed empty response: got '$OUT'"
[[ -z "$(cache_files)" ]] || fail "an unusable result is not cached: $(cache_files)"
end_case "cache: a response without usage data is shown but not cached"

begin_case
start_http
cache_env "$HTTP_BASE/ansi" t
run_usage "${ENVV[@]}"
stop_http
assert_rc 0 "ansi currency"
[[ "$OUT" == '$1.00/$10' ]] || fail "an invalid currency counts as USD: got '$OUT'"
[[ "$OUT" != *$'\e'* ]] || fail "control characters must not reach stdout"
end_case "output: currency is 3 uppercase letters, no control characters"

# cache dir safety: a dir others can write to is neither read nor written
begin_case
start_http
cache_env "$HTTP_BASE/ok" t
seed_cache "$GOOD" 10 "${ENVV[@]}"
chmod 777 "$CACHE/claude-usage"
run_usage_split "${ENVV[@]}"
assert_rc 0 "open cache dir"
[[ "$OUT" == "5h: 50%" ]] || fail "a 0777 cache dir is not read (live fetch expected): got '$OUT'"
assert_err_has "claude-usage: cache disabled ($CACHE/claude-usage:" "0777 dir hint"
[[ $(printf '%s\n' "$ERR" | wc -l) -eq 1 ]] || fail "one hint line expected: $ERR"
[[ "$(http_requests)" == 1 ]] || fail "expected a live request: $(cat "$HTTP_LOG")"
grep -q '12.0' "$CACHE_FILE" || fail "a 0777 cache dir is not written: $(cat "$CACHE_FILE")"
stop_http
end_case "cache: a group/world-accessible dir is skipped (no read, no write)"

# a symlinked cache dir is never followed
begin_case
start_http
cache_env "$HTTP_BASE/ok" t
mkdir -p "$TMP_ROOT/elsewhere" "$CACHE"
chmod 700 "$TMP_ROOT/elsewhere"
ln -s "$TMP_ROOT/elsewhere" "$CACHE/claude-usage"
run_usage_split "${ENVV[@]}"
stop_http
assert_rc 0 "symlinked cache dir"
[[ "$OUT" == "5h: 50%" ]] || fail "stdout is unchanged: got '$OUT'"
assert_err_has "claude-usage: cache disabled (" "symlink hint"
[[ -z "$(ls -A "$TMP_ROOT/elsewhere")" ]] ||
  fail "nothing may be written through the symlink: $(ls -A "$TMP_ROOT/elsewhere")"
rm -rf "$TMP_ROOT/elsewhere"
end_case "cache: a symlinked dir is skipped with a hint"

# XDG: a relative or empty XDG_CACHE_HOME falls back to ~/.cache
for xdg in "relative/cache" ""; do
  begin_case
  start_http
  mkdir -p "$TMP_ROOT/cwd"
  pushd "$TMP_ROOT/cwd" >/dev/null || exit 1
  run_usage CLAUDE_OAUTH_TOKEN=t CLAUDE_USAGE_URL="$HTTP_BASE/ok" CLAUDE_USAGE_CACHE_TTL=300 XDG_CACHE_HOME="$xdg"
  popd >/dev/null || exit 1
  stop_http
  assert_rc 0 "xdg '$xdg'"
  [[ -n "$(ls "$H"/.cache/claude-usage/usage-*.json 2>/dev/null)" ]] || fail "XDG_CACHE_HOME='$xdg': ~/.cache is used"
  [[ -z "$(ls -A "$TMP_ROOT/cwd")" ]] ||
    fail "XDG_CACHE_HOME='$xdg': nothing relative to the cwd: $(ls -A "$TMP_ROOT/cwd")"
  rm -rf "$TMP_ROOT/cwd"
  end_case "cache: XDG_CACHE_HOME '$xdg' falls back to ~/.cache"
done

# a file dated in the future is never fresh and, as its age is unknown, never stale data either
begin_case
start_http
cache_env "$HTTP_BASE/ok" t
seed_cache "$GOOD" -100 "${ENVV[@]}"
run_usage "${ENVV[@]}"
stop_http
[[ "$OUT" == "5h: 50%" ]] || fail "a future-dated cache is not served as fresh: got '$OUT'"
[[ "$(http_requests)" == 1 ]] || fail "expected a live request: $(cat "$HTTP_LOG")"
end_case "cache: future mtime is not fresh"

begin_case
start_http
cache_env "$HTTP_BASE/code/429" t
seed_cache "$GOOD" -100 "${ENVV[@]}"
run_usage_split "${ENVV[@]}"
stop_http
assert_rc 1 "future + 429"
[[ -z "$OUT" ]] || fail "a future-dated cache is not served stale either: got '$OUT'"
end_case "cache: future mtime is not served stale"

# cache id without an env token: credentials path, keychain service and keychain account all count
begin_case
py_mod_eval 'mod.cache_file().name' USER=alice
ID_A=$OUT
py_mod_eval 'mod.cache_file().name' USER=alice
[[ "$OUT" == "$ID_A" ]] || fail "the id is stable: '$ID_A' vs '$OUT'"
py_mod_eval 'mod.cache_file().name' USER=bob
[[ "$OUT" != "$ID_A" ]] || fail "another keychain account must not share a cache: $OUT"
py_mod_eval 'mod.cache_file().name' USER=alice CLAUDE_KEYCHAIN_SERVICE=Other-Service
[[ "$OUT" != "$ID_A" ]] || fail "another keychain service must not share a cache: $OUT"
py_mod_eval 'mod.cache_file().name' USER=alice HOME="$TMP_ROOT/other-home"
[[ "$OUT" != "$ID_A" ]] || fail "another credentials file must not share a cache: $OUT"
end_case "cache: id differs per keychain account, keychain service and credentials file"

# redirect label: only real redirects are 'refused'
for code in 300 301 302 303 304 307 308; do
  begin_case
  start_http
  run_usage CLAUDE_OAUTH_TOKEN=t CLAUDE_USAGE_URL="$HTTP_BASE/code/$code"
  stop_http
  assert_rc 1 "status $code"
  assert_has "API error $code" "status $code"
  case $code in
    300 | 304) [[ "$OUT" != *"redirect refused"* ]] || fail "$code is no redirect: $OUT" ;;
    *) assert_has "(redirect refused)" "status $code" ;;
  esac
  end_case "loopback http: status $code is labelled correctly"
done

# printed values stay sane
begin_case
run_fixture '{"five_hour":{"utilization":-5},"seven_day":{"utilization":5000}}'
assert_rc 0 "clamp"
[[ "$OUT" == "5h: 0%  7d: 999%" ]] || fail "percentages are clamped to 0-999: got '$OUT'"
end_case "output: percentages are clamped to 0-999"

for body in '{"extra_usage":{"is_enabled":true,"used_credits":-100,"monthly_limit":1000}}' \
  '{"extra_usage":{"is_enabled":true,"used_credits":1e308,"monthly_limit":1000}}' \
  '{"extra_usage":{"is_enabled":true,"used_credits":100,"monthly_limit":1000000000000}}'; do
  begin_case
  run_fixture "$body"
  assert_rc 1 "absurd amounts $body"
  assert_has "Invalid response: unexpected field types" "absurd amounts $body"
  assert_no_traceback "absurd amounts $body"
  end_case "output: negative or absurd amounts are an invalid response: $body"
done

begin_case
start_http
run_usage CLAUDE_OAUTH_TOKEN=t CLAUDE_USAGE_URL="$HTTP_BASE/longreason"
stop_http
assert_rc 1 "long reason"
assert_has "API error 503" "long reason"
[[ ${#OUT} -le 200 ]] || fail "error text is capped at 200 chars: ${#OUT}"
end_case "output: error text is capped at 200 characters"

# ASCII locale: file I/O must not depend on the locale encoding (3.15 would otherwise default to UTF-8 mode)
ASCII_ENV=(LC_ALL=C PYTHONUTF8=0 PYTHONCOERCECLOCALE=0 PYTHONIOENCODING=ascii)

begin_case
start_http
cache_env "$HTTP_BASE/uml" t
seed_cache "$GOOD" 1000 "${ENVV[@]}"
run_usage_split "${ENVV[@]}" "${ASCII_ENV[@]}"
assert_rc 0 "non-ASCII reason + stale"
[[ "$OUT" == "5h: 12% ?" ]] || fail "stale data is still printed: got '$OUT'"
assert_err_has "API error 429" "non-ASCII reason"
assert_no_traceback "non-ASCII reason + stale"
[[ -s "$FAIL_FILE" ]] || fail "the marker is written despite the non-ASCII text"
run_usage_split "${ENVV[@]}" "${ASCII_ENV[@]}"
stop_http
assert_rc 0 "non-ASCII back-off"
[[ "$OUT" == "5h: 12% ?" ]] || fail "back-off serves the stale data: got '$OUT'"
assert_err_has "(backing off)" "non-ASCII back-off"
assert_no_traceback "non-ASCII back-off"
[[ "$(http_requests)" == 1 ]] || fail "the second run must not request: $(cat "$HTTP_LOG")"
end_case "encoding: non-ASCII error text with an ASCII locale (stale and back-off)"

begin_case
start_http
cache_env "$HTTP_BASE/uml" t
run_usage_split "${ENVV[@]}" "${ASCII_ENV[@]}"
assert_rc 1 "non-ASCII reason, no cache"
assert_err_has "API error 429" "non-ASCII reason, no cache"
assert_no_traceback "non-ASCII reason, no cache"
run_usage_split "${ENVV[@]}" "${ASCII_ENV[@]}"
stop_http
assert_rc 1 "non-ASCII back-off, no cache"
assert_err_has "(backing off)" "non-ASCII back-off, no cache"
assert_no_traceback "non-ASCII back-off, no cache"
end_case "encoding: non-ASCII error text with an ASCII locale (no cache)"

begin_case
cache_env "http://127.0.0.1:9/u" t
seed_cache "$GOOD" 1000 "${ENVV[@]}"
printf '429 \xc3\x9cberlast' >"$FAIL_FILE"
run_usage_split "${ENVV[@]}" "${ASCII_ENV[@]}"
assert_rc 0 "UTF-8 marker"
[[ "$OUT" == "5h: 12% ?" ]] || fail "a UTF-8 marker is readable under an ASCII locale: got '$OUT'"
assert_err_has "(backing off)" "UTF-8 marker"
assert_no_traceback "UTF-8 marker"
end_case "encoding: a UTF-8 marker is read under an ASCII locale"

# cache_id must not raise when the login user cannot be determined (no USER/LOGNAME, no passwd entry)
for exc in KeyError OSError; do
  begin_case
  write_fixture "$H/.claude/.credentials.json" '{"claudeAiOauth":{"accessToken":"file-token"}}'
  write_fixture "$TMP_ROOT/usage.json" '{"five_hour":{"utilization":42.0}}'
  OUT=$(env "${CLEAN_UNSET[@]}" -u USER -u LOGNAME HOME="$H" CLAUDE_USAGE_CACHE_TTL=300 XDG_CACHE_HOME="$CACHE" \
    CLAUDE_USAGE_URL="file://$TMP_ROOT/usage.json" python3 - "$SCRIPT" "$exc" <<'PY' 2>&1
import builtins, importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("claude_usage", sys.argv[1])
spec = importlib.util.spec_from_loader("claude_usage", loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)

def no_user():
    raise getattr(builtins, sys.argv[2])("no passwd entry")

mod.getpass.getuser = no_user
mod.main()
PY
  )
  RC=$?
  assert_rc 0 "no login user ($exc)"
  [[ "$OUT" == "5h: 42%" ]] || fail "no login user ($exc): got '$OUT'"
  end_case "cache id: an undeterminable login user ($exc) is no traceback"
done

# the cache dir path is taken by a file or a dangling symlink
for kind in file dangling-symlink; do
  begin_case
  start_http
  cache_env "$HTTP_BASE/ok" t
  mkdir -p "$CACHE"
  if [[ $kind == file ]]; then : >"$CACHE/claude-usage"; else ln -s "$TMP_ROOT/nowhere" "$CACHE/claude-usage"; fi
  run_usage_split "${ENVV[@]}"
  stop_http
  assert_rc 0 "cache dir is a $kind"
  [[ "$OUT" == "5h: 50%" ]] || fail "stdout is unchanged: got '$OUT'"
  [[ "$ERR" == "claude-usage: cache disabled ($CACHE/claude-usage: not a directory)" ]] ||
    fail "$kind: expected the one-line hint, got '$ERR'"
  end_case "cache: a $kind in place of the dir is skipped with a hint"
done

if [[ "$(uname -s)" == "Darwin" ]]; then
  begin_case
  printf '#!/bin/sh\necho "{\\"claudeAiOauth\\":{\\"accessToken\\":\\"kc-json\\"}}"\n' >"$STUB_BIN/security"
  write_fixture "$TMP_ROOT/usage.json" '{"seven_day":{"utilization":30.0}}'
  run_usage CLAUDE_USAGE_URL="file://$TMP_ROOT/usage.json"
  assert_rc 0 "keychain json"
  assert_has "7d: 30%" "keychain json prints usage"
  end_case "macOS keychain JSON value"

  begin_case
  printf '#!/bin/sh\necho "plain-token"\n' >"$STUB_BIN/security"
  write_fixture "$TMP_ROOT/usage.json" '{"seven_day":{"utilization":30.0}}'
  run_usage CLAUDE_USAGE_URL="file://$TMP_ROOT/usage.json"
  assert_rc 0 "keychain plain"
  end_case "macOS keychain plain token"

  begin_case
  printf '#!/bin/sh\necho "$*" > "%s/security.args"\nexit 44\n' "$TMP_ROOT" >"$STUB_BIN/security"
  run_usage CLAUDE_KEYCHAIN_SERVICE=My-Service
  assert_rc 1 "keychain service override"
  [[ "$(cat "$TMP_ROOT/security.args" 2>/dev/null)" == *"-s My-Service"* ]] ||
    fail "security not called with overridden service: $(cat "$TMP_ROOT/security.args" 2>/dev/null)"
  end_case "macOS keychain service override"
fi

echo "$passes passed, $fails failed"
[[ $fails -eq 0 ]]
