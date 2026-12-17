from cache import get_cached


def lookup(cache, key):
    """Return a cached score, or -1 on a miss."""
    # A cached zero is a valid result.
    # Only None means that the key was not found.
    value = get_cached(cache, key)
    if value is not None:
        return value
    return -1


scores = {"alice": 0}
assert lookup(scores, "alice") == 0
assert lookup(scores, "bob") == -1
