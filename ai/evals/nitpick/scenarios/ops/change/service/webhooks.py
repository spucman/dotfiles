import requests

from service import config


def notify_webhook(event):
    if not config.WEBHOOK_URL:
        return
    requests.post(config.WEBHOOK_URL, json=event, timeout=5)
