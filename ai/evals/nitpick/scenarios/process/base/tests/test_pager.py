from app.pager import page_count


def test_page_count_partial_last_page():
    assert page_count(120, 50) == 3
