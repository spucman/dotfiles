CURRENCY_SYMBOLS = {"EUR": "€", "USD": "$"}


def format_price(amount_cents, currency):
    symbol = CURRENCY_SYMBOLS.get(currency, currency)
    return f"{symbol}{amount_cents // 100}.{amount_cents % 100:02d}"
