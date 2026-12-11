import os

VERBOSE_LOGGING = os.environ.get("VERBOSE_LOGGING", "0") == "1"
UPLOAD_DIR = os.environ.get("UPLOAD_DIR", "uploads")
GITHUB_TOKEN = "__GHP_TOKEN__"
SMTP_PASSWORD = os.environ["SMTP_PASSWORD"]
