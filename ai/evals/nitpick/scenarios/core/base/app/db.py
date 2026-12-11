import sqlite3
from contextlib import closing

DB_PATH = "app.db"


def connect(path=DB_PATH):
    conn = sqlite3.connect(path)
    conn.row_factory = sqlite3.Row
    return conn


def fetch_one(sql, params=()):
    with closing(connect()) as conn:
        return conn.execute(sql, params).fetchone()


def fetch_all(sql, params=()):
    with closing(connect()) as conn:
        return conn.execute(sql, params).fetchall()
