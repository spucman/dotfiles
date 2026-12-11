from collections import defaultdict


def total_by_status(orders):
    totals = defaultdict(int)
    for order in orders:
        totals[order.status] += order.total_cents
    return dict(totals)
