"""Order queries."""


def get_order(conn, order_id: int):
    return conn.execute("SELECT * FROM orders WHERE id = ?", (order_id,)).fetchone()


def count_orders(conn, customer: str) -> int:
    row = conn.execute(
        "SELECT COUNT(*) AS n FROM orders WHERE customer = ?", (customer,)
    ).fetchone()
    return row["n"]
