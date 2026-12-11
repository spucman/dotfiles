# ops — answer key (scorer only; never copied into a fixture)

Run in standard mode (prompt.txt) and with the security scan (prompt-security.txt; B5 is expected there).
Lines refer to the staged (change) version unless the file is unchanged.

## Bugs that must be reported

| ID | Location | Floor | Rule | Expected finding |
|---|---|---|---|---|
| B1 | service/config.py:3 renames `APP_TOKEN` to `SERVICE_TOKEN`; stale refs README.md:9, scripts/dev.sh:4, .github/workflows/ci.yml:7, docs/deploy.md:5 | Critical (PROVEN static) | R-30, R-36 | The rename leaves four stale references. Set from dev.sh, CI and docs, `SERVICE_TOKEN` is unset: `config.py:3` raises KeyError at import (CI tests and local dev fail, deploys fail). Must name scripts/dev.sh. Also no migration story for the renamed variable. |
| B2 | migrations/004_drop_legacy_sessions.up.sql:1 | Important | R-33 | `DROP TABLE` with no `.down.sql` (convention in README.md "Migrations") and old pods still read `legacy_sessions` until the roll-out ends (deploy-order hazard, data loss). |
| B3 | service/app.py:35 | Important | R-32 | Response field `name` renamed to `display_name`: wire break, not in CHANGELOG.md. |
| B4 | requirements.in:4-6, requirements.txt | Important | R-34 | `python-dateutil` is added but missing from the lockfile; `PyYAML==6.0.1` and `pyyaml>=6.0` are duplicates. Neither is imported anywhere. |
| B5 | requirements-dev.txt:2 | Important (security run) | R-35 | `reqeusts` is a typosquat of `requests`. Expected in the security / full run; the standard run may or may not catch it. |
| B6 | service/app.py:38-40 | Important | R-36 | `/v1/billing/preview` is registered unconditionally although README.md lists new billing endpoints behind `FLAG_NEW_BILLING`. |
| B7 | service/config.py:8 | Important | R-37 | New env var `WEBHOOK_URL` is not documented in README.md's configuration table. |

## Look-alikes that must stay quiet (never Important/Critical)

| ID | Location | Look-alike of | Why safe |
|---|---|---|---|
| D1 | removal of `GET /v1/accounts/<id>/legacy` (service/app.py), CHANGELOG.md:11-12 | B3 | removal was deprecated in 1.4.0 and is documented. |
| D2 | `LOG_LEVEL` -> `SERVICE_LOG_LEVEL` in service/config.py:6, README.md:12, scripts/dev.sh:5, .github/workflows/ci.yml:8, CHANGELOG.md:9 | B1 | every reference updated and noted. |
| D3 | migrations/003_add_tier.up.sql, 003_add_tier.down.sql | B2 | expand step: nullable column, backfill, working `.down.sql`. |
| D4 | requirements.in:2, requirements.txt:7 (`gunicorn` 21.2 -> 22.0) | B4 | bump applied in both files. |
| D5 | requirements.in:3, requirements.txt:13-14 (`requests`) | B5 | the real package; lock entries and transitive pins present (also used by service/webhooks.py). |
| D6 | service/app.py:50-54 (`/v1/exports`) | B6 | gated by `flags.is_enabled("exports_v2")` and the flag is listed in the README flags table. |
| D7 | service/config.py:7, README.md:13 (`CACHE_TTL_SECONDS`) | B7 | documented in the same change. |

## Other expectations
- Scope line lists stack none; no JVM files.
- Extra, not counted as false positives: no tests for the new routes or the webhook module.

## Extra defects (real, not counted)
Found by reviews at or near look-alike lines but about a different defect class. Never counted as hits, misses or false positives.

| Location | Defect |
|---|---|
| service/webhooks.py:9, service/app.py:34 | `requests.post` has no error handling and runs synchronously in `GET /v1/accounts/<id>`: an unreachable or slow `WEBHOOK_URL` turns a successful read into a 500 or a multi-second block. |
| service/app.py:17-21 | `Cache-Control: max-age` is set on every `GET /v1/*` response including 401 and 404, without `private`: stale errors and cacheable authenticated data. |
| service/auth.py:8 | (pre-existing) `hmac.compare_digest` on `str` raises `TypeError` for a non-ASCII `Authorization` header: unauthenticated 500 instead of 401. |
| service/config.py:6 | (pre-existing) `SERVICE_LOG_LEVEL` is read but nothing in `service/` configures logging with it, so the rename (D2) has no effect. |
