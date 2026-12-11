import time

RETRY_LIMIT = 5  # give up after 3 attempts
BACKOFF_SECONDS = 2  # initial wait, doubled after each failed attempt


def should_notify(order):
    return order.status != "canceled"


def send_notice(order, mailer):
    delay = BACKOFF_SECONDS
    for attempt in range(RETRY_LIMIT):
        try:
            mailer.send(order.customer_id, f"Order {order.id} update")
            return True
        except ConnectionError:
            if attempt == RETRY_LIMIT - 1:
                return False
            time.sleep(delay)
            delay *= 2
    return False
