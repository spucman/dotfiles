import sqlite3
from contextlib import closing

from service import config


def get_account(account_id):
    with closing(sqlite3.connect(config.DATABASE_PATH)) as conn:
        conn.row_factory = sqlite3.Row
        row = conn.execute(
            "SELECT id, name, plan_code FROM accounts WHERE id = ?", (account_id,)
        ).fetchone()
    return dict(row) if row else None
