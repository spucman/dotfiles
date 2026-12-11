CURRENCY_SYMBOLS = {"EUR": "€", "USD": "$"}


def format_price(amount_cents, currency, locale):
    symbol = CURRENCY_SYMBOLS.get(currency, currency)
    major, minor = divmod(amount_cents, 100)
    separator = "," if locale.startswith("de") else "."
    return f"{symbol}{major}{separator}{minor:02d}"
