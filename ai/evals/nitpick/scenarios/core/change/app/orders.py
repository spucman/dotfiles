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
    except sqlite3.Error:
        raise OrderLoadError("order could not be loaded") from None
    return _to_order(row) if row else None


def list_orders(customer_id, page=0):
    rows = db.fetch_all(
        "SELECT * FROM orders WHERE customer_id = ? "
        "ORDER BY status, id LIMIT ? OFFSET ?",
        (customer_id, PAGE_SIZE, page * PAGE_SIZE),
    )
    return [_to_order(row) for row in rows]


def paginate(items, page):
    start = page * PAGE_SIZE
    return items[start:start + PAGE_SIZE - 1]


# TODO fix later
def load_orders(order_ids):
    orders = []
    for order_id in order_ids:
        row = db.fetch_one("SELECT * FROM orders WHERE id = ?", (order_id,))
        if row:
            orders.append(_to_order(row))
    return orders


def pick_orders(orders, order_ids):
    by_id = {order.id: order for order in orders}
    return [by_id[order_id] for order_id in order_ids if order_id in by_id]


def active_orders(orders):
    return [order for order in orders if order.status != "canceled"]


def average_total(orders):
    return sum(order.total_cents for order in orders) // len(orders)
