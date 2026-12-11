"""In-process message bus.

Delivery is at-least-once: a handler may receive the same message twice.
"""
from dataclasses import dataclass
from typing import Callable

_handlers = {}


@dataclass(frozen=True)
class Message:
    id: str
    topic: str
    account_id: str = ""
    amount: int = 0


def subscribe(topic: str, handler: Callable[[Message], None]) -> None:
    _handlers.setdefault(topic, []).append(handler)


def publish(topic: str, payload: dict) -> None:
    msg = Message(id=payload["id"], topic=topic,
                  account_id=payload.get("account_id", ""),
                  amount=payload.get("amount", 0))
    for handler in _handlers.get(topic, []):
        handler(msg)
