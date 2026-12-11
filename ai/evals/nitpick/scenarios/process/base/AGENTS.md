# AGENTS.md

## Conventions

- Python 3.11; code is formatted and import-sorted by ruff (`ruff format`, `ruff check`).
- All database access goes through `app/repo.py`; handlers never import `sqlite3` or write SQL themselves.
- Handlers return plain dicts, lists or strings; they never build HTTP responses.
- New public functions get a one-line docstring.
