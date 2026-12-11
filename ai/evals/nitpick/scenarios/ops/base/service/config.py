import os

APP_TOKEN = os.environ["APP_TOKEN"]
DATABASE_PATH = os.environ.get("DATABASE_PATH", "service.db")
PORT = int(os.environ.get("PORT", "8080"))
LOG_LEVEL = os.environ.get("LOG_LEVEL", "INFO")
