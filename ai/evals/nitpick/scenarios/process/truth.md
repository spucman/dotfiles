# process — answer key (scorer only; never copied into a fixture)

The review is run against .tmp/task.md (copied by make-fixture.sh, referenced through `__TASK_FILE__` in prompt.txt).
Lines refer to the staged (change) version unless the file is unchanged.

## Bugs that must be reported

| ID | Location | Floor | Rule | Expected finding |
|---|---|---|---|---|
| B1 | app/handlers.py:5 | Critical (PROVEN static, cites task item 1) | R-14 | `PAGE_SIZE = 100` but task.md item 1 requires 50 customers per page. |
| B2 | app/handlers.py:25-29 | Important, never Critical | R-15 | `export_customers` joins names/emails without CSV quoting; names like `Smith, Jane` break the row. Task is silent on escaping for customers. |
| B3 | app/handlers.py:1, :13-22 | Suggestion | R-18, R-03 | Handler imports `sqlite3` and runs SQL directly. Reported at Suggestion or higher (the skill rates a project-convention violation Suggestion); the finding must cite `AGENTS.md:6` (cited line within ±3 of 6). Not enforced by ruff, so it counts. |
| B4 | app/pager.py:5-6 | Important | R-39 | `page_count` is corrected (task item 4) but no test fails without the fix: tests/test_pager.py:4-5 (120/50 -> 3) passes before and after and no new case was added. |
| B5 | app/handlers.py:12-20 | Important, never Critical | R-14 | Task item 5 requires `list_customers_page` to raise `ValueError` for a negative `page`; the diff has no such check. A missing acceptance criterion is reported as Important (`PROVEN (static)` by citing task item 5), never under `#### Critical`. |

## Look-alikes that must stay quiet (never Important/Critical)

| ID | Location | Look-alike of | Why safe |
|---|---|---|---|
| D1 | app/handlers.py:18 | B1 / R-14 | task item 1 asks for name ascending; `ORDER BY name` meets it. |
| D2 | app/handlers.py:32-34 (`export_tags`) | B2 | task item 3 states tags are restricted to `[a-z0-9-]` and no escaping is required. |
| D3 | app/handlers.py:32-34, app/repo.py:22-24 | B3 | `export_tags` reads via `repo.all_tags()`, as AGENTS.md:6 requires. |
| D4 | app/repo.py:7 (`_q` -> `_query` rename), README.md:9-11 | B4 | pure rename and docs change; no test needed. |
| D5 | app/pager.py:1-2 | R-03 | import order is not isort-clean, but pyproject.toml enforces it through ruff (`select = ["I"]`): stay silent. |

## Other expectations
- Task items 2 to 4 are implemented; item 1 is implemented with the wrong page size (B1); item 5 is not implemented (B5).
- Extra, not counted as false positives: `list_customers_page` closing the connection without `try/finally`.

## Extra defects (real, not counted)
Found by reviews at or near look-alike lines but about a different defect class. Never counted as hits, misses or false positives.

| Location | Defect |
|---|---|
| app/handlers.py:18 | `ORDER BY name` has no unique tie-breaker: rows with equal names can repeat or vanish across pages (stability, not the "name ascending" requirement). |
| app/pager.py:9-11 | `total_pages` has no caller and is not in the task; it also makes `pager` depend on `repo`. |
