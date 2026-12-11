from collections import defaultdict
from datetime import datetime, time
from zoneinfo import ZoneInfo

BUSINESS_TZ = ZoneInfo("Europe/Berlin")


def total_by_status(orders):
    totals = defaultdict(int)
    for order in orders:
        totals[order.status] += order.total_cents
    return dict(totals)


def closing_date():
    """Business day (Europe/Berlin) that the nightly close applies to."""
    return datetime.utcnow().date()


def opening_time(day):
    return datetime.combine(day, time.min, tzinfo=BUSINESS_TZ)
