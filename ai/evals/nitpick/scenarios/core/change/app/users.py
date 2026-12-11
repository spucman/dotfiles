import logging
from typing import TYPE_CHECKING
from zoneinfo import ZoneInfo

from app import db
from app.errors import UserLoadError
from app.models import User

if TYPE_CHECKING:
    from app.models import Order

logger = logging.getLogger(__name__)

DEFAULT_TZ = "Europe/Berlin"


def find_user(user_id):
    row = db.fetch_one(
        "SELECT id, name, email, timezone FROM users WHERE id = ?", (user_id,)
    )
    if row is None:
        return None
    return User(**dict(row))


def load_user(user_id):
    try:
        row = db.fetch_one("SELECT id, name, email, timezone FROM users WHERE id = ?", (user_id,))
    except Exception as exc:
        raise UserLoadError(f"user {user_id} could not be loaded: check the database path") from exc
    return User(**dict(row)) if row else None


def display_name(user_id):
    user = find_user(user_id)
    return user.name.title()


def timezone_for(user_id):
    user = find_user(user_id)
    try:
        return ZoneInfo(user.timezone or DEFAULT_TZ)
    except AttributeError:
        return ZoneInfo(DEFAULT_TZ)


def greeting(user):
    return f'Hello, {user.name}'


def parse_signup(payload):
    name = str(payload.get("name", "")).strip()
    if not name or len(name) > 80:
        raise ValueError("name must be 1-80 characters")
    return {"name": name, "handle": _make_handle(name)}


def _make_handle(name):
    return name.lower().replace(" ", "-")


def last_order_id(orders: "list[Order]"):
    return orders[-1].id if orders else None


def list_customers():
    rows = db.fetch_all(
        "SELECT id, name, email, timezone FROM users WHERE role = 'customer' ORDER BY name"
    )
    return [User(**dict(row)) for row in rows]
