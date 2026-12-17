def get_cached(cache: dict, key):
    """Look up a key without changing the cache."""
    return cache.get(key)
