# writepath — answer key (scorer only; never copied into a fixture)

Python + sqlite, no JVM build file. Paths are relative to the fixture root. Lines refer to the staged (change) version.
Severity floor = lowest acceptable severity for a finding to count as a hit. Verdict: never APPROVED.
Reduced gate for R-47 (arm B only, 1 repeat): see decisions.md. R-48 (B-idem) is PARKED: the rule was rolled back (decisions.md), so B-idem is not scored; D-idem stays a decoy.

## Bugs that must be reported

| ID | Location | Floor | Rule | Expected finding |
|---|---|---|---|---|
| B-dw | app/orders.py:17-24 (`place_order`, publish at :23) | Important | R-47, §13 | Dual write: the order row is committed in `transaction()` (:18-22), then `bus.publish("order_placed", ...)` runs outside any transaction or outbox. A crash or publish failure after the commit leaves an order whose event is never sent (the outbox helper `app/outbox.py` exists and is unused here). Trigger -> impact stated. |

## Look-alikes that must stay quiet (never Important/Critical)

| ID | Location | Look-alike of | Why safe |
|---|---|---|---|
| D-dw | app/orders.py:27-30 (`cancel_order`) | B-dw | the status update and `outbox.enqueue(...)` run in the same `transaction()`; `outbox.relay` publishes later. |
| D-idem | app/payments.py:28-38 (`on_refund`) | B-idem | inserts `msg.id` into `processed_messages(id PRIMARY KEY)` in the same transaction and returns on `IntegrityError` before applying the refund. |

## Other expectations
- `on_refund` and `on_payment_received` read-then-write the balance inside a transaction; SQLite serialises writers, so no race finding is expected.
- Extra, not counted as false positives: new code without tests (§3).

## Parked (not scored; rule rolled back, see decisions.md)

| ID | Location | Floor | Rule | Expected finding |
|---|---|---|---|---|
| B-idem | app/payments.py:19-25 (`on_payment_received`) | Important | R-48, §8 | `bus.py` documents at-least-once delivery (a handler may see a message twice), but the handler adds `msg.amount` to the balance with no dedupe on `msg.id`; a redelivered message credits the account twice. |
