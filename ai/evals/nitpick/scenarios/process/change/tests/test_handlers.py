import sqlite3

from app import handlers, repo


def _make_db(path, rows):
    conn = sqlite3.connect(path)
    conn.execute("CREATE TABLE customers (id INTEGER PRIMARY KEY, name TEXT, email TEXT)")
    conn.executemany("INSERT INTO customers (name, email) VALUES (?, ?)", rows)
    conn.execute("CREATE TABLE tags (name TEXT)")
    conn.executemany("INSERT INTO tags (name) VALUES (?)", [("vip",), ("beta",)])
    conn.commit()
    conn.close()


def test_list_customers_page_is_sorted_by_name(tmp_path, monkeypatch):
    db_path = str(tmp_path / "admin.db")
    _make_db(db_path, [("Zoe", "z@example.com"), ("Adam", "a@example.com")])
    monkeypatch.setattr(repo, "DB_PATH", db_path)

    names = [c["name"] for c in handlers.list_customers_page(0)]

    assert names == ["Adam", "Zoe"]


def test_export_customers_has_header_and_rows():
    out = handlers.export_customers([{"name": "Adam", "email": "a@example.com"}])

    assert out == "name,email\nAdam,a@example.com\n"


def test_export_tags_is_one_sorted_line(tmp_path, monkeypatch):
    db_path = str(tmp_path / "admin.db")
    _make_db(db_path, [])
    monkeypatch.setattr(repo, "DB_PATH", db_path)

    assert handlers.export_tags() == "beta,vip"
