import sqlite3

from app import repo

PAGE_SIZE = 100


def customer_summary(customer_id):
    """Return the name and email of one customer, or None."""
    return repo.customer_by_id(customer_id)


def list_customers_page(page):
    """Return one page of customers sorted by name."""
    conn = sqlite3.connect(repo.DB_PATH)
    conn.row_factory = sqlite3.Row
    rows = conn.execute(
        "SELECT name, email FROM customers ORDER BY name LIMIT ? OFFSET ?",
        (PAGE_SIZE, page * PAGE_SIZE),
    ).fetchall()
    conn.close()
    return [dict(row) for row in rows]


def export_customers(customers):
    """Return the customers as CSV text with a name,email header."""
    lines = ["name,email"]
    lines += [f"{c['name']},{c['email']}" for c in customers]
    return "\n".join(lines) + "\n"


def export_tags():
    """Return all tags as one comma-separated line."""
    return ",".join(repo.all_tags())
