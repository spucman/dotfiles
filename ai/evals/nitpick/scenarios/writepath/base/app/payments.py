"""Account balances."""


def open_account(conn, account_id: str) -> None:
    conn.execute("INSERT OR IGNORE INTO accounts (id) VALUES (?)", (account_id,))


def get_balance(conn, account_id: str) -> int:
    row = conn.execute(
        "SELECT balance FROM accounts WHERE id = ?", (account_id,)
    ).fetchone()
    return row["balance"]
