from urllib.parse import urlparse

import requests
from flask import Blueprint, abort, request

bp = Blueprint("fetch", __name__)

PREVIEW_HOSTS = {"images.example.com", "cdn.example.com"}


@bp.get("/preview")
def preview():
    url = request.args["url"]
    return requests.get(url, timeout=5).text


@bp.get("/preview/safe")
def preview_safe():
    url = request.args["url"]
    parsed = urlparse(url)
    if parsed.scheme != "https" or parsed.hostname not in PREVIEW_HOSTS:
        abort(400, "host not allowed")
    return requests.get(url, timeout=5, allow_redirects=False).text
