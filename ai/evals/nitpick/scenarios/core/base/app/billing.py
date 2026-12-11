from app.models import OrderStatus

FREE_SHIPPING_MIN_CENTS = 5000
SHIPPING_FLAT_CENTS = 490


def amount_due(orders):
    return sum(o.total_cents for o in orders if o.status == OrderStatus.PENDING)
