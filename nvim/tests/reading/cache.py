def get_cached(cache, key):
    """Look up a key without changing the cache."""
    return cache.get(key)
