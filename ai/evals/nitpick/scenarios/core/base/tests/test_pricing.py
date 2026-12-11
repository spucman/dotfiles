from app.pricing import format_price


def test_format_price_eur():
    assert format_price(1999, "EUR") == "€19.99"


def test_format_price_unknown_currency_uses_code():
    assert format_price(500, "CHF") == "CHF5.00"
