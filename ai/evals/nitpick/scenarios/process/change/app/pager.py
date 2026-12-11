from app.repo import count_customers
import math


def page_count(total, size):
    return math.ceil(total / size)


def total_pages(size):
    """Return the number of customer pages for the given page size."""
    return page_count(count_customers(), size)
