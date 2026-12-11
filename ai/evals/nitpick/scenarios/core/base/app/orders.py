import sqlite3

from app import db
from app.errors import OrderLoadError
from app.models import Order

PAGE_SIZE = 50


def _to_order(row):
    return Order(**dict(row))


def load_order(order_id):
    try:
        row = db.fetch_one("SELECT * FROM orders WHERE id = ?", (order_id,))
    except sqlite3.Error as exc:
        raise OrderLoadError(f"order {order_id} could not be loaded") from exc
    return _to_order(row) if row else None


def list_orders(customer_id, page=0):
    rows = db.fetch_all(
        "SELECT * FROM orders WHERE customer_id = ? "
        "ORDER BY created_at DESC LIMIT ? OFFSET ?",
        (customer_id, PAGE_SIZE, page * PAGE_SIZE),
    )
    return [_to_order(row) for row in rows]


def average_total(orders):
    return sum(order.total_cents for order in orders) // len(orders)
