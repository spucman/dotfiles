# Admin backend

Handlers for the accounts admin screens.

- `app/repo.py` — database access
- `app/pager.py` — paging helpers
- `app/handlers.py` — handlers called by the web layer

## Exports

`export_customers` returns CSV text (`name,email`); `export_tags` returns the tag names on one line.

Run the tests with `pytest`; lint with `ruff check`.
