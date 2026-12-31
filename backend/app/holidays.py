"""Which trailers the home screen favors today (Matt, 2026-12-30).

By TMDB id. A movie that isn't here, or has no trailer, is simply passed over,
and random picks fill the rest, so the list can name more than one library has.
"""

from __future__ import annotations

import random
from collections.abc import Callable
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from .config import get_settings

SLOTS = 8


@dataclass(frozen=True)
class Holiday:
    name: str
    on: Callable[[date], bool]
    movies: tuple[int, ...] = ()
    universe: str | None = None  # instead of a list: everything tagged with this
    most: int = SLOTS            # leave the rest to other movies
    alone: bool = False          # nothing else that day, even if it's fewer than SLOTS
    repeat: bool = False         # the same ones over and over until it's full


def _days(month: int, first: int, last: int | None = None) -> Callable[[date], bool]:
    return lambda d: d.month == month and first <= d.day <= (last or first)


def thanksgiving(year: int) -> date:
    """The fourth Thursday of November."""
    first = date(year, 11, 1)
    return first + timedelta(days=(3 - first.weekday()) % 7 + 21)


def _thanksgiving_week(d: date) -> bool:
    t = thanksgiving(d.year)
    return t - timedelta(days=3) <= d <= t + timedelta(days=3)  # Monday to Sunday


def christmas_season(d: date) -> bool:
    return d.month == 12 or (d.month == 1 and d.day <= 6)


_GHOSTBUSTERS = (620, 2978, 425909, 967847)

# In order: where two overlap (New Year's is inside the Christmas season), the
# first one picks first.
HOLIDAYS: tuple[Holiday, ...] = (
    Holiday("New Year's", lambda d: (d.month, d.day) in ((12, 31), (1, 1)),
            (2978, 13485)),  # Ghostbusters II, Holiday Inn
    Holiday("Christmas", christmas_season, universe="christmas", most=SLOTS // 2),
    Holiday("Groundhog Day", _days(2, 2), (137,), repeat=True),  # of course
    Holiday("Valentine's Day", _days(2, 14),
            (2493, 1824, 50546, 9602, 15144, 812, 10882, 787)),
    Holiday("April Fools' Day", _days(4, 1),  # the spoofs
            (37136, 37137, 36593, 2665, 957, 4256, 9417, 8005, 11072)),
    Holiday("May the 4th", _days(5, 4),
            (11, 1891, 1892, 1893, 1894, 1895, 140607, 181808, 181812, 330459, 348350)),
    Holiday("Jurassic Park", _days(6, 11),  # opened June 11, 1993
            (329, 330, 331, 135397, 351286, 507086), alone=True),
    Holiday("Independence Day", _days(7, 1, 4), (602, 2024, 2059, 6637, 1571)),
    Holiday("Moon landing", _days(7, 20), (549559,)),
    Holiday("Back to the Future Day", _days(10, 21), (105, 165, 196)),
    Holiday("Halloween", _days(10, 15, 31),
            (*_GHOSTBUSTERS, 13353, 9637, 736073, 736074, 4256, 601, 927, 9479)),
    Holiday("Thanksgiving", _thanksgiving_week, (2609, 13479)),
)


def today() -> date:
    return datetime.now(ZoneInfo(get_settings().timezone)).date()


def featured(pool: list, d: date | None = None, rng: random.Random | None = None) -> list:
    """SLOTS movies for the home screen's trailers, out of [pool] (movies with a
    trailer), holiday ones first. The app shuffles what it gets."""
    d, rng = d or today(), rng or random.Random()
    picks: list = []
    for h in (h for h in HOLIDAYS if h.on(d)):
        fits = [m for m in pool if m not in picks
                and (h.universe in (m.universes or []) if h.universe else m.tmdb_id in h.movies)]
        if not fits:
            continue
        if h.repeat:
            return (fits * SLOTS)[:SLOTS]
        picks += rng.sample(fits, min(len(fits), max(0, h.most - len(picks))))
        if h.alone:
            return picks
    # The rest: anything, but not more Christmas on top of the Christmas half.
    capped = {h.universe for h in HOLIDAYS if h.on(d) and h.universe}
    rest = [m for m in pool if m not in picks and not capped & set(m.universes or [])]
    return picks + rng.sample(rest, min(len(rest), SLOTS - len(picks)))
