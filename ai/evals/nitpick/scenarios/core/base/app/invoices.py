from app.pricing import format_price


def render_line(item):
    price = format_price(item["cents"], "EUR")
    return f"{item['name']}: {price}"


def render_invoice(items):
    return "\n".join(render_line(item) for item in items)
