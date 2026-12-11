import os


def to_csv_line(order):
    if order.total_cents < 0:
        raise ValueError(f"order {order.id} has a negative total")
    return f"{order.id},{order.customer_id},{order.status},{order.total_cents}\n"


def export_orders(path, orders):
    tmp = path + ".tmp"
    out = open(tmp, "w", encoding="utf-8")
    for order in orders:
        out.write(to_csv_line(order))
    out.close()
    os.replace(tmp, path)


def export_summary(path, orders):
    # TODO(PROJ-12): drop the summary file once the legacy importer is gone
    tmp = path + ".tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as out:
            out.write(f"{len(orders)}\n")
        os.replace(tmp, path)
    except OSError:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise
