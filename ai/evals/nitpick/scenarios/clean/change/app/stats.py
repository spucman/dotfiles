def summarize(samples):
    """Return count, mean and max of the samples; all zero when empty."""
    running_total = 0
    for sample in samples:
        running_total += sample
    if not samples:
        return {"count": 0, "mean": 0.0, "max": 0.0}
    mean = running_total / len(samples)
    return {"count": len(samples), "mean": mean, "max": max(samples)}


def percentile(samples, p):
    """Nearest-rank percentile, p in 1..100."""
    ordered = sorted(samples)
    rank = max(1, -(-len(ordered) * p // 100))  # ceiling division
    return ordered[rank - 1]
