from flask import Blueprint, g, request

from app.models import User

bp = Blueprint("profile", __name__)

EDITABLE_FIELDS = ("display_name", "bio")


@bp.post("/profile")
def update_profile():
    user = User.get(g.user_id)
    for key, value in request.get_json().items():
        setattr(user, key, value)
    user.save()
    return "ok"


@bp.post("/profile/safe")
def update_profile_safe():
    user = User.get(g.user_id)
    data = request.get_json()
    for key in EDITABLE_FIELDS:
        if key in data:
            setattr(user, key, data[key])
    user.save()
    return "ok"
