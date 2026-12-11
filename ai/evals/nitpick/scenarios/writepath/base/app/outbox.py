"""Transactional outbox: events are stored with the business write and relayed later."""
import json

from app import bus


def enqueue(conn, topic: str, payload: dict) -> None:
    conn.execute(
        "INSERT INTO outbox (topic, payload) VALUES (?, ?)",
        (topic, json.dumps(payload)),
    )


def relay(conn) -> int:
    """Publish every unpublished outbox row and mark it published."""
    rows = conn.execute(
        "SELECT id, topic, payload FROM outbox WHERE published = 0 ORDER BY id"
    ).fetchall()
    for row in rows:
        bus.publish(row["topic"], json.loads(row["payload"]))
        conn.execute("UPDATE outbox SET published = 1 WHERE id = ?", (row["id"],))
    return len(rows)
