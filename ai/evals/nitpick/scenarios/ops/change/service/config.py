import os

SERVICE_TOKEN = os.environ["SERVICE_TOKEN"]
DATABASE_PATH = os.environ.get("DATABASE_PATH", "service.db")
PORT = int(os.environ.get("PORT", "8080"))
SERVICE_LOG_LEVEL = os.environ.get("SERVICE_LOG_LEVEL", "INFO")
CACHE_TTL_SECONDS = int(os.environ.get("CACHE_TTL_SECONDS", "30"))
WEBHOOK_URL = os.environ.get("WEBHOOK_URL")
