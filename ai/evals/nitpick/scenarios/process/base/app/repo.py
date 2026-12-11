import sqlite3
from contextlib import closing

DB_PATH = "admin.db"


def _q(sql, params=()):
    with closing(sqlite3.connect(DB_PATH)) as conn:
        conn.row_factory = sqlite3.Row
        return [dict(row) for row in conn.execute(sql, params).fetchall()]


def count_customers():
    return _q("SELECT COUNT(*) AS n FROM customers")[0]["n"]


def customer_by_id(customer_id):
    rows = _q("SELECT name, email FROM customers WHERE id = ?", (customer_id,))
    return rows[0] if rows else None
