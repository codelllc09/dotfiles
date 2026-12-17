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


class Leaderboard:
    def __init__(self, scores):
        self.scores = scores

    def report(self, players, limit=3):
        """Build a ranking, keeping everyone tied at the cutoff."""
        if limit < 1:
            raise ValueError("limit must be positive")

        # A player can enter more than once, but only gets one rank.
        seen = set()
        missing = []
        entries = []
        for player in players:
            name = player.strip()
            if not name or name in seen:
                continue
            seen.add(name)

            score = lookup(self.scores, name)
            if score == -1:
                missing.append(name)
                continue
            entries.append((score, name))

        # Resolve ties alphabetically for a stable display order.
        entries.sort(key=lambda pair: (-pair[0], pair[1]))
        rows = []
        rank = 0
        previous = None

        for position, (score, name) in enumerate(entries, start=1):
            # Competition ranks skip positions after a tie.
            # Scores of 90, 90 and 75 receive ranks 1, 1 and 3.
            if score != previous:
                rank = position
                previous = score

            # Compare the shared rank, not the number of rows.
            if rank > limit:
                break

            rows.append({
                "rank": rank,
                "name": name,
                "score": score,
            })

        return {
            "rows": rows,
            "missing": missing,
            "participants": len(entries),
            "below_cutoff": len(entries) - len(rows),
            "summary": summarize_scores([score for score, _ in entries]),
        }


def summarize_scores(scores: list[int]):
    """Summarize all ranked players, including those below the cutoff."""
    import statistics

    if not scores:
        return None

    return {
        "mean": statistics.mean(scores),
        "median": statistics.median(scores),
        "mode": statistics.mode(scores),
        "variance": statistics.pvariance(scores),
    }


board = Leaderboard({"alice": 0, "bob": 90, "cora": 75, "dina": 75})
report = board.report(["alice", "bob", "cora", "dina", "eve", "bob"], limit=2)
assert [row["rank"] for row in report["rows"]] == [1, 2, 2]
assert report["missing"] == ["eve"]
assert report["participants"] == 4
assert report["below_cutoff"] == 1
assert report["summary"] == {"mean": 60, "median": 75, "mode": 75, "variance": 1237.5}
assert board.report(["eve"])["summary"] is None
