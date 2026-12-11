import hmac

from service import config


def is_authorized(header_value):
    expected = f"Bearer {config.SERVICE_TOKEN}"
    return hmac.compare_digest(header_value or "", expected)
