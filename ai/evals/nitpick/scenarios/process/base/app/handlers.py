from app import repo


def customer_summary(customer_id):
    """Return the name and email of one customer, or None."""
    return repo.customer_by_id(customer_id)
