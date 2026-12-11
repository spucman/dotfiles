# compute summary numbers
def summarize(samples):
    tmp = 0
    for s in samples:
        tmp += s
    if not samples:
        return {'count':0,'mean':0.0,'max':0.0}
    mean = tmp / len(samples)
    return {'count':len(samples),'mean':mean,'max':max(samples)}


# nearest-rank percentile, p in 1..100
def percentile(samples, p):
    ordered = sorted(samples)
    rank = max(1, -(-len(ordered) * p // 100))   # ceil
    return ordered[rank - 1]
