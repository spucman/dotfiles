from app.models import OrderStatus

FREE_SHIPPING_MIN_CENTS = 5000
SHIPPING_FLAT_CENTS = 490


def amount_due(orders):
    return sum(
        o.total_cents for o in orders if o.status not in (OrderStatus.PAID, "canceled")
    )


def shipping_cents(total_cents):
    if total_cents >= FREE_SHIPPING_MIN_CENTS:
        return SHIPPING_FLAT_CENTS
    return 0
