import logging

from app import db
from app.models import User

logger = logging.getLogger(__name__)

DEFAULT_TZ = "Europe/Berlin"


def find_user(user_id):
    row = db.fetch_one(
        "SELECT id, name, email, timezone FROM users WHERE id = ?", (user_id,)
    )
    if row is None:
        return None
    return User(**dict(row))


def list_customers():
    rows = db.fetch_all(
        "SELECT id, name, email, timezone FROM users WHERE role = 'customer' ORDER BY id"
    )
    return [User(**dict(row)) for row in rows]
