"""Order queries and order commands."""
from app import bus, outbox
from app.db import transaction


def get_order(conn, order_id: int):
    return conn.execute("SELECT * FROM orders WHERE id = ?", (order_id,)).fetchone()


def count_orders(conn, customer: str) -> int:
    row = conn.execute(
        "SELECT COUNT(*) AS n FROM orders WHERE customer = ?", (customer,)
    ).fetchone()
    return row["n"]


def place_order(conn, customer: str, total: int) -> int:
    with transaction(conn):
        cur = conn.execute(
            "INSERT INTO orders (customer, total) VALUES (?, ?)", (customer, total)
        )
        order_id = cur.lastrowid
    bus.publish("order_placed", {"id": f"order-{order_id}", "customer": customer})
    return order_id


def cancel_order(conn, order_id: int) -> None:
    with transaction(conn):
        conn.execute("UPDATE orders SET status = 'cancelled' WHERE id = ?", (order_id,))
        outbox.enqueue(conn, "order_cancelled", {"id": f"order-{order_id}-cancelled"})
