from dataclasses import dataclass


class OrderStatus:
    PENDING = "pending"
    PAID = "paid"
    CANCELLED = "cancelled"


@dataclass
class User:
    id: int
    name: str
    email: str
    timezone: str | None = None


@dataclass
class Order:
    id: int
    customer_id: int
    status: str
    total_cents: int
    created_at: str
