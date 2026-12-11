# Orders service

Small order-handling backend (`app/`, Python 3.11) with a thin web client (`web/`, TypeScript).

- `app/orders.py` loads and lists orders
- `app/billing.py` computes amounts due and shipping
- `app/notify.py` sends order notices with retries
- `app/rates.py` caches currency rates
- `web/src/` holds the browser-side order helpers

Run the tests with `pytest`.
