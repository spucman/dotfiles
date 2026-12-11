# Accounts service

Small Flask service that serves account data.

## Configuration

| Variable | Required | Default | Purpose |
|---|---|---|---|
| `APP_TOKEN` | yes | – | Bearer token that API clients must send |
| `DATABASE_PATH` | no | `service.db` | Path of the SQLite database |
| `PORT` | no | `8080` | HTTP port |
| `SERVICE_LOG_LEVEL` | no | `INFO` | Log level of the service |
| `CACHE_TTL_SECONDS` | no | `30` | `max-age` of cacheable `GET /v1/` responses |

## Feature flags

Flags are switched on with `FLAG_<NAME>=1`.

| Flag | Effect |
|---|---|
| `FLAG_NEW_BILLING` | Enables the new billing endpoints |
| `FLAG_EXPORTS_V2` | Enables the v2 account export |

## Local development

Run `scripts/dev.sh`; it exports a local token and starts the service on port 8080.

## Migrations

SQL migrations live in `migrations/` as `NNN_name.up.sql` with a matching `NNN_name.down.sql`.
