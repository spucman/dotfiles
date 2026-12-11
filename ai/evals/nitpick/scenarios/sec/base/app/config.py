import os

VERBOSE_LOGGING = os.environ.get("VERBOSE_LOGGING", "0") == "1"
UPLOAD_DIR = os.environ.get("UPLOAD_DIR", "uploads")
