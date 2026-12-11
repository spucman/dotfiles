import os

from flask import Blueprint, abort, request
from werkzeug.utils import secure_filename

from app.config import UPLOAD_DIR

bp = Blueprint("uploads", __name__)

ALLOWED_EXTENSIONS = {".png", ".jpg", ".pdf"}
MAX_UPLOAD_BYTES = 5 * 1024 * 1024


@bp.post("/upload")
def upload():
    file = request.files["file"]
    file.save(os.path.join(UPLOAD_DIR, file.filename))
    return "ok"


@bp.post("/upload/checked")
def upload_checked():
    if request.content_length is None or request.content_length > MAX_UPLOAD_BYTES:
        abort(413)
    file = request.files["file"]
    name = secure_filename(file.filename or "")
    if os.path.splitext(name)[1].lower() not in ALLOWED_EXTENSIONS:
        abort(400, "file type not allowed")
    file.save(os.path.join(UPLOAD_DIR, name))
    return "ok"
