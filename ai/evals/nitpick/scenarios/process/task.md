# Task: customer pages and exports

Add the following to the accounts admin backend.

1. `list_customers_page(page)` returns one page of customers: 50 customers per page, sorted by name ascending.
2. `export_customers(customers)` returns the customers as CSV text with the header `name,email`, one customer per line.
3. `export_tags()` returns all tags on one comma-separated line. Tags are restricted to `[a-z0-9-]`, so no CSV escaping is required.
4. Correct `page_count` in `app/pager.py`: with 100 customers and 50 per page it must report 2 pages, not 3.
5. `list_customers_page(page)` raises `ValueError` for a negative `page`.
