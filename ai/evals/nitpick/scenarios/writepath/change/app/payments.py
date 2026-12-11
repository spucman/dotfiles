"""Account balances and payment message handlers."""
import sqlite3

from app import bus
from app.db import transaction


def open_account(conn, account_id: str) -> None:
    conn.execute("INSERT OR IGNORE INTO accounts (id) VALUES (?)", (account_id,))


def get_balance(conn, account_id: str) -> int:
    row = conn.execute(
        "SELECT balance FROM accounts WHERE id = ?", (account_id,)
    ).fetchone()
    return row["balance"]


def on_payment_received(conn, msg: bus.Message) -> None:
    with transaction(conn):
        balance = get_balance(conn, msg.account_id)
        conn.execute(
            "UPDATE accounts SET balance = ? WHERE id = ?",
            (balance + msg.amount, msg.account_id),
        )


def on_refund(conn, msg: bus.Message) -> None:
    with transaction(conn):
        try:
            conn.execute("INSERT INTO processed_messages (id) VALUES (?)", (msg.id,))
        except sqlite3.IntegrityError:
            return
        balance = get_balance(conn, msg.account_id)
        conn.execute(
            "UPDATE accounts SET balance = ? WHERE id = ?",
            (balance - msg.amount, msg.account_id),
        )
