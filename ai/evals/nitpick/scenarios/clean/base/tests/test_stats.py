from app.stats import percentile, summarize


def test_summarize_empty():
    assert summarize([]) == {"count": 0, "mean": 0.0, "max": 0.0}


def test_summarize_values():
    assert summarize([1.0, 3.0]) == {"count": 2, "mean": 2.0, "max": 3.0}


def test_percentile_nearest_rank():
    assert percentile([1, 2, 3, 4], 50) == 2
