"""What comes on after the last episode of a show: the closest one in the
library (Matt, 2027-01-01: "autoplay a new related or similar show")."""

from __future__ import annotations

ENOUGH = 0.3  # less alike than this: better nothing than something random


def closeness(mine: list[str] | None, theirs: list[str] | None, place: int | None = None) -> float:
    """Shared genres (0 to 1), plus up to 1 when TMDB itself names the show
    ([place] = where in its list). A cartoon doesn't follow a live show."""
    a, b = set(mine or []), set(theirs or [])
    score = len(a & b) / len(a | b) if a and b else 0.0
    if place is not None:
        score += max(0.25, 1 - place / 40)
    if ("Animation" in a) != ("Animation" in b):
        score -= 0.5
    return score


def best(genres: list[str] | None, candidates: list[dict], related: list[int] | None = None) -> dict | None:
    """[candidates]: {"tmdb_id", "genres", "rating", ...}, only ones that have
    something left to watch. Shows TMDB doesn't know never start by themselves."""
    place = {t: i for i, t in enumerate(related or [])}
    scored = [(closeness(genres, c["genres"], place.get(c["tmdb_id"])), c["rating"] or 0, c)
              for c in candidates if c["tmdb_id"]]
    top = max(scored, key=lambda s: s[:2], default=None)
    return top[2] if top and top[0] >= ENOUGH else None
