# Changelog

## 1.5.0

### Added
- v2 account export behind `FLAG_EXPORTS_V2`.

### Changed
- `LOG_LEVEL` is now `SERVICE_LOG_LEVEL` (README, `scripts/dev.sh` and CI updated).

### Removed
- `GET /v1/accounts/<id>/legacy`, deprecated since 1.4.0. Use `GET /v1/accounts/<id>` instead.

## 1.4.0

### Added
- Account export endpoint.

### Deprecated
- `GET /v1/accounts/<id>/legacy` is deprecated and will be removed in 1.5.
