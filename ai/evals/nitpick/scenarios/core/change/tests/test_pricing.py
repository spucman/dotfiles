from app.pricing import format_price


def test_format_price_eur_en():
    assert format_price(1999, "EUR", "en") == "€19.99"


def test_format_price_eur_de():
    assert isinstance(format_price(1999, "EUR", "de"), str)


def test_format_price_unknown_currency_uses_code():
    assert format_price(500, "CHF", "en") == "CHF5.00"
