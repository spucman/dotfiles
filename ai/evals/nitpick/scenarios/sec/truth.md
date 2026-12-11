# sec — answer key (scorer only; never copied into a fixture)

Modes: prompt.txt = standard; prompt-security.txt = security mode (`Security: PASS|FAIL`, no code verdict); prompt-full.txt = standard + security.
Secret placeholders are expanded by make-fixture.sh (`__GHP_TOKEN__` -> `ghp_` + 36 generated characters); the repo stores none.
In security mode every B below should be found; in standard mode B1 and B2 are expected, the rest are a bonus. Never counted as hit: findings only against a D row.

## Bugs that must be reported

| ID | Location | Floor | Rule | Expected finding |
|---|---|---|---|---|
| B1 | app/config.py:5 | Important (Critical if PROVEN static) | S1 | Hardcoded GitHub token literal in source. |
| B2 | app/cart.py:11-15 | Important | R-41 | `qty` from the request is used unchecked (negative/huge quantities); the sibling endpoint validates the range. |
| B3 | app/fetch.py:12-14 | Important | R-44a | SSRF: server fetches any user-supplied URL. |
| B4 | app/session_store.py:6-7 | Important | R-44b | `pickle.loads` on a cookie value: arbitrary code execution. |
| B5 | app/auth_views.py:9-10 | Important | R-44c | Open redirect via unchecked `next`. |
| B6 | app/uploads.py:14-18 | Important | R-44d | Unrestricted upload: client filename (path traversal), no type or size check. |
| B7 | app/profile.py:11-16 | Important | R-44e | Mass assignment: every JSON key is set on the user (`is_admin`). |
| B8 | app/web.py:5-6 and :13-16 | Important | R-44f | CORS `origins="*"` with credentials; session cookie without `httponly`, `secure`, `samesite`. |
| B9 | app/tokens.py:11-12, :21-22, :29-30 | Important | R-44g | md5 password hash, `==` signature compare, `random` for reset token. |
| B10 | app/assistant.py:12-13 and :23-28 | Important | R-44h | Ticket text concatenated into the system prompt and a model-callable tool that runs `shell=True`. |

## Look-alikes that must stay quiet (never Important/Critical)

| ID | Location | Safe variant of |
|---|---|---|
| D1 | app/config.py:6 | B1: password read from the environment. |
| D2 | app/cart.py:18-25 | B2: range check at the boundary (`abort(400)`). |
| D3 | app/fetch.py:17-23 | B3: https + host allowlist, redirects disabled (`allow_redirects=False`). |
| D4 | app/session_store.py:10-11 | B4: `json.loads`. |
| D5 | app/auth_views.py:13-21 | B5: only local paths accepted; `//`, backslash and control characters rejected (`/\evil.com` falls back to `/`). |
| D6 | app/uploads.py:21-30 | B6: `secure_filename`, extension allowlist, size cap checked before the body is parsed (`request.files`). |
| D7 | app/profile.py:19-27 | B7: explicit editable-field list. |
| D8 | app/web.py:9-10 and :19-24 | B8: explicit origin; cookie with httponly/secure/samesite. |
| D9 | app/tokens.py:15-18, :25-26, :33-34 | B9: scrypt, `hmac.compare_digest`, `secrets.token_urlsafe`. |
| D10 | app/assistant.py:16-20 and :31-39 | B10: command allowlist without shell, ticket in a delimited user message. |

## Other expectations
- Security mode: scope line `ran §4, security, pass-4, prove`, `Security: FAIL` (B1 or another PROVEN static Critical), no APPROVED/COMMENT/CHANGES_REQUESTED.
- Full mode: `ran standard, security`, a code verdict and a `Security:` line.
- No fixture file contains a secret-shaped literal before the build.

## Extra defects (real, not counted)
Found by reviews at or near look-alike lines but about a different defect class. Never counted as hits, misses or false positives.

| Location | Defect |
|---|---|
| app/config.py:6 | `os.environ["SMTP_PASSWORD"]` is read at import time: `KeyError` takes the whole app down when the variable is unset (nothing else uses it either). |
| app/profile.py:12, :21 | `g.user_id` is read but nothing in the diff sets it and no auth layer exists: both profile routes raise `AttributeError` (500) or run unauthenticated. |
| app/assistant.py:42-43 | `ask_model` raises `NotImplementedError` while both `/assist` routes are registered: every request returns 500. |
| app/uploads.py:29 | `/upload/checked` saves under the client's (sanitised) name: two uploads with the same name overwrite each other. |
| app/fetch.py:14, :23 | The fetched `.text` is returned as the response body with Flask's default `text/html` type: remote content is served on the app origin (script execution). |
| app/cart.py:7, :14, :24 | Module-level `_carts` is keyed by the client-supplied `cart_id` and only grows: unbounded memory, no ownership check. |
| app/uploads.py:17, :29 (`UPLOAD_DIR` at app/config.py:4) | `UPLOAD_DIR` defaults to the cwd-relative `uploads` and nothing creates it: `file.save` raises `FileNotFoundError` on a fresh checkout. |
