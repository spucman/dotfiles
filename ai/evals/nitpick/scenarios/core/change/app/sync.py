import logging
import threading
from concurrent.futures import ThreadPoolExecutor

import requests

logger = logging.getLogger(__name__)

RATES_URL = "https://rates.internal.example/v1/latest"
PUSH_URL = "https://orders.internal.example/v1/orders"

_totals = {}
_audit = []
_audit_lock = threading.Lock()


def _add_total(customer_id, cents):
    _totals[customer_id] = _totals.get(customer_id, 0) + cents


def _record_audit(order_id):
    with _audit_lock:
        _audit.append(order_id)


def fetch_rates():
    response = requests.get(RATES_URL)
    response.raise_for_status()
    return response.json()


def push_order(order):
    response = requests.post(
        PUSH_URL,
        json={"id": order.id, "total": order.total_cents},
        timeout=5,
    )
    response.raise_for_status()
    _add_total(order.customer_id, order.total_cents)
    _record_audit(order.id)


def sync_all(orders):
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(push_order, orders))
    logger.info("synced %d orders", len(orders))
    return dict(_totals)
