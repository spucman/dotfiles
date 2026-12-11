from urllib.parse import urlparse

from flask import Blueprint, redirect, request

bp = Blueprint("auth_views", __name__)


@bp.get("/login/done")
def login_done():
    return redirect(request.args.get("next", "/"))


@bp.get("/logout/done")
def logout_done():
    target = request.args.get("next", "/")
    parsed = urlparse(target)
    if parsed.netloc or parsed.scheme or not target.startswith("/") or target.startswith("//"):
        target = "/"
    if "\\" in target or not target.isprintable():
        target = "/"
    return redirect(target)
